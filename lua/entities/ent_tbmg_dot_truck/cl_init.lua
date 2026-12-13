include("shared.lua")

local DRIVER_MODELS = {
    "models/player/group01/male_02.mdl",
    "models/player/group01/male_05.mdl",
    "models/player/group01/male_08.mdl",
    "models/player/group01/female_02.mdl",
}

-- Arrow board lamps, as { x, z } on the back of the board (x = the truck's right)
local function Arrow(dir, shaftFrom)
    local t = {}
    for x = shaftFrom, 24, 8 do t[#t + 1] = { x * dir, 94 } end
    t[#t + 1] = { 29 * dir, 94 }
    for _, c in ipairs({ { 22, 4.5 }, { 16, 8.5 }, { 10, 11 } }) do
        t[#t + 1] = { c[1] * dir, 94 + c[2] }
        t[#t + 1] = { c[1] * dir, 94 - c[2] }
    end
    return t
end

local function Both()
    local t = Arrow(1, 0)
    for _, p in ipairs(Arrow(-1, 8)) do t[#t + 1] = p end
    return t
end

local BOARD = { left = Arrow(-1, -24), right = Arrow(1, -24), both = Both(), block = {} }
for x = -28, 28, 8 do BOARD.block[#BOARD.block + 1] = { x, 94 } end      -- a straight bar

local HINGE = Vector(0, -68, 80)                        -- the board folds forward, flat over the bed
local LIT, DARK = Color(255, 176, 34), Color(78, 52, 18)
local LAMP_MIN, LAMP_MAX = Vector(-1.2, -0.4, -1.2), Vector(1.2, 0.4, 1.2)

function ENT:DrawBoard()
    local up = self:GetNWBool("TBMG_BoardUp", false) and 1 or 0
    self.BoardFrac = math.Approach(self.BoardFrac or up, up, FrameTime() * 0.6)
    local down = (1 - self.BoardFrac) * 90
    local hinge = self:LocalToWorld(HINGE)
    local ang = self:LocalToWorldAngles(Angle(0, 0, -down))

    if not IsValid(self.BoardMdl) then
        self.BoardMdl = ClientsideModel("models/tbmg/vehicles/dot_board.mdl", RENDERGROUP_OPAQUE)
        if not IsValid(self.BoardMdl) then return end
        self.BoardMdl:SetNoDraw(true)
    end
    self.BoardMdl:SetPos(hinge)
    self.BoardMdl:SetAngles(ang)
    self.BoardMdl:SetupBones()
    self.BoardMdl:DrawModel()

    local on = up == 1 and self:GetNWBool("TBMG_Lights", false) and (CurTime() % 1.0) < 0.7
    render.SetColorMaterial()
    for _, p in ipairs(BOARD[self:GetNWString("TBMG_DOTSide", "left")] or BOARD.left) do
        render.DrawBox(LocalToWorld(Vector(p[1], -1.9, p[2] - HINGE.z), angle_zero, hinge, ang), ang, LAMP_MIN, LAMP_MAX, on and LIT or DARK)
    end
end

function ENT:Initialize()
    self:SetRenderBounds(Vector(-90, -260, -10), Vector(90, 150, 190))
end

function ENT:OnRemove()
    if IsValid(self.DriverMdl) then self.DriverMdl:Remove() end
    if IsValid(self.BoardMdl) then self.BoardMdl:Remove() end
end

function ENT:Draw()
    if TBMG_JEEP_BODY and TBMG_JEEP_BODY.Draw then
        TBMG_JEEP_BODY.Draw(self, self:GetNWString("TBMG_ModelKey", "tow_truck"), {
            driverModel = DRIVER_MODELS[math.Clamp(self:GetDriverVariant(), 1, #DRIVER_MODELS)],
            hasDriver   = self:GetEngineActive(),
            sirenOn     = self:GetNWBool("TBMG_Lights", false),
        })
    else
        self:DrawModel()
    end
    if self:GetNWString("TBMG_ModelKey", "tow_truck") == "dot_truck" then self:DrawBoard() end
end

local Rope = Material("cable/cable2")

--- The tow ropes on everything this truck is dragging off
function ENT:DrawRopes()
    if CurTime() > (self.NextRopeScan or 0) then
        self.NextRopeScan = CurTime() + 0.3
        self.Roped = {}
        for _, ent in ipairs(ents.FindByClass("prop_*")) do
            if ent:GetNWEntity("TBMG_RopeTo") == self then self.Roped[#self.Roped + 1] = ent end
        end
    end
    local a = self:LocalToWorld(Vector(0, -184, 62))
    for _, prop in ipairs(self.Roped or {}) do
        if IsValid(prop) then
            local b = prop:WorldSpaceCenter()
            render.SetMaterial(Rope)
            render.DrawBeam(a, b, 2.6, 0, (b - a):Length() / 24, Color(190, 196, 204))
            render.SetColorMaterial()
            render.DrawSphere(b, 3, 8, 8, Color(40, 42, 48))
        end
    end
end

function ENT:DrawTranslucent()
    if self:GetNWString("TBMG_ModelKey", "tow_truck") == "heavy_wrecker" then self:DrawRopes() end
    if TBMG_JEEP_BODY and TBMG_JEEP_BODY.DrawLights then
        TBMG_JEEP_BODY.DrawLights(self, self:GetEngineActive(), self:GetNWBool("TBMG_Lights", false), self:GetNWString("TBMG_ModelKey", "tow_truck"))
    end
end
