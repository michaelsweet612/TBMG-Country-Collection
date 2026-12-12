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

local LIT, DARK = Color(255, 176, 34), Color(78, 52, 18)
local LAMP_MIN, LAMP_MAX = Vector(-1.2, -0.4, -1.2), Vector(1.2, 0.4, 1.2)

function ENT:DrawBoard()
    local on = self:GetNWBool("TBMG_Lights", false) and (CurTime() % 1.0) < 0.7
    local ang = self:GetAngles()
    render.SetColorMaterial()
    for _, p in ipairs(BOARD[self:GetNWString("TBMG_DOTSide", "left")] or BOARD.left) do
        render.DrawBox(self:LocalToWorld(Vector(p[1], -69.2, p[2])), ang, LAMP_MIN, LAMP_MAX, on and LIT or DARK)
    end
end

function ENT:Initialize()
    self:SetRenderBounds(Vector(-90, -260, -10), Vector(90, 150, 190))
end

function ENT:OnRemove()
    if IsValid(self.DriverMdl) then self.DriverMdl:Remove() end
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

function ENT:DrawTranslucent()
    if TBMG_JEEP_BODY and TBMG_JEEP_BODY.DrawLights then
        TBMG_JEEP_BODY.DrawLights(self, self:GetEngineActive(), self:GetNWBool("TBMG_Lights", false), self:GetNWString("TBMG_ModelKey", "tow_truck"))
    end
end
