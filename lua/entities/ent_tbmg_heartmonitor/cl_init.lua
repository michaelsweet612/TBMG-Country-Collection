include("shared.lua")

local Cable = Material("cable/cable2")
local GREEN, RED, AMBER = Color(90, 255, 130), Color(255, 80, 70), Color(255, 196, 60)
local WIRE, PAD = Color(30, 30, 34), Color(235, 236, 240)

function ENT:Initialize()
    self:SetRenderBounds(Vector(-90, -90, -10), Vector(90, 90, 40))
end

--- Height of the trace at phase p (0..1 through one beat)
local function Beat(mode, p)
    if mode == 2 then
        if p < 0.10 then return math.sin(p / 0.10 * math.pi) * 3 end            -- P
        if p < 0.20 then return 0 end
        if p < 0.24 then return -4 end                                          -- Q
        if p < 0.30 then return 22 end                                          -- R
        if p < 0.35 then return -7 end                                          -- S
        if p < 0.50 then return 0 end
        if p < 0.68 then return math.sin((p - 0.50) / 0.18 * math.pi) * 6 end   -- T
        return 0
    elseif mode == 1 then
        return math.max(0, math.sin(p * math.pi * 2)) ^ 3 * 11                  -- each push on the chest
    end
    return 0
end

local function Screen(mode)
    local now = CurTime()
    surface.SetDrawColor(4, 18, 10, 255)
    surface.DrawRect(0, 0, 100, 66)
    local col = mode == 2 and GREEN or (mode == 3 and RED or AMBER)
    surface.SetDrawColor(col)
    local rate = mode == 2 and 1.25 or 1.8
    local lastY = 42 - Beat(mode, (now * rate) % 1)
    for x = 3, 97, 2 do
        local y = 42 - Beat(mode, (now * rate + x / 46) % 1)
        surface.DrawLine(x - 2, lastY, x, y)
        surface.DrawLine(x - 2, lastY + 1, x, y + 1)
        lastY = y
    end
    local text = mode == 2 and "HR 74" or (mode == 3 and "NO PULSE" or (mode == 1 and "CPR" or "CHECKING"))
    draw.SimpleText(text, "DermaDefaultBold", 4, 3, col)
end

--- Where the two pads are stuck on the patient
local function Pads(body)
    local out = {}
    for _, name in ipairs({ "ValveBiped.Bip01_Spine2", "ValveBiped.Bip01_Spine1" }) do
        local bone = body:LookupBone(name)
        local mat = bone and body:GetBoneMatrix(bone)
        local p = mat and mat:GetTranslation() or (body:WorldSpaceCenter() + Vector(0, 0, #out * 3))
        out[#out + 1] = p + Vector(0, 0, 5)
    end
    return out
end

function ENT:Draw()
    self:DrawModel()

    local body = self:GetBody()
    if IsValid(body) then
        local plug = self:LocalToWorld(Vector(-1.2, 4.2, 1.9))
        local pads = Pads(body)
        render.SetColorMaterial()
        for _, pad in ipairs(pads) do
            render.DrawSphere(pad, 1.5, 8, 8, PAD)
        end
        render.SetMaterial(Cable)
        for _, pad in ipairs(pads) do
            local slack = LerpVector(0.5, plug, pad)
            slack.z = math.min(plug.z, pad.z) - 1
            render.DrawBeam(plug, slack, 0.55, 0, 1, WIRE)
            render.DrawBeam(slack, pad, 0.55, 0, 1, WIRE)
        end
    end

    if self:GetPos():DistToSqr(EyePos()) > 900 * 900 then return end
    local ang = self:LocalToWorldAngles(Angle(0, 180, 90))
    cam.Start3D2D(self:LocalToWorld(Vector(3.8, 4.02, 10.1)), ang, 0.1)
        Screen(self:GetMode())
    cam.End3D2D()
end
