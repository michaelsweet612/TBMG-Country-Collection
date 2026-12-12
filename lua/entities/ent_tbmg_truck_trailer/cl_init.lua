include("shared.lua")

-- SEMI TRAILER (client). The trailer is the entity's own compiled model. The advert
-- is a model skin; the side stripes are repainted to match the tractor.

local GlowMat = Material("sprites/light_glow02_add")

function ENT:Initialize()
    self.IsTBMGTruckPart = true
    self:SetRenderBounds(Vector(-212, -72, -12), Vector(176, 72, 168))
end

local function PaintStripe(self)
    local info  = TBMG_VehInfo("semi_civ")
    local style = math.Clamp(self:GetPaintStyle(), 1, #TBMG_TRUCK_PAINTS)
    if not info or self.StripeStyle == style then return end
    local col = info.skins[style]
    for i, path in ipairs(self:GetMaterials()) do
        if string.find(path, "trailer_stripe", 1, true) then
            self:SetSubMaterial(i - 1, string.format("models/tbmg/vehicles/paint_%02x%02x%02x", col.r, col.g, col.b))
            self.StripeStyle = style
        end
    end
end

function ENT:Draw()
    if not (TBMG_JEEP_BODY and TBMG_JEEP_BODY.Draw) then self:DrawModel() return end
    if isentity(self) then PaintStripe(self) end

    local cab    = self:GetCabEnt()
    local tanker = self:GetNWBool("TBMG_Tanker", false)
    local blown = self:GetNWBool("TBMG_TankBlown", false)
    TBMG_JEEP_BODY.Draw(self, blown and "tanker_wreck" or tanker and "tanker" or "trailer", {
        skin  = tanker and 0 or (math.Clamp(self:GetAdVariant(), 1, 8) - 1),
        speed = IsValid(cab) and cab:GetCabSpeed() or 0,
    })
end

-- black smoke pouring out of a ripped-open tank
function ENT:Think()
    if not self:GetNWBool("TBMG_TankBlown", false) or CurTime() < (self.NextSmoke or 0) then return end
    self.NextSmoke = CurTime() + 0.12
    local pos = self:LocalToWorld(Vector(math.Rand(-20, 80), math.Rand(-20, 20), 130))
    local emitter = ParticleEmitter(pos)
    if not emitter then return end
    local p = emitter:Add("particle/particle_smokegrenade", pos)
    if p then
        p:SetVelocity(Vector(math.Rand(-15, 15), math.Rand(-15, 15), math.Rand(55, 100)))
        p:SetDieTime(math.Rand(2.5, 3.6))
        p:SetStartAlpha(190)
        p:SetEndAlpha(0)
        p:SetStartSize(math.Rand(22, 32))
        p:SetEndSize(math.Rand(90, 130))
        p:SetColor(24, 22, 22)
        p:SetAirResistance(30)
    end
    emitter:Finish()
end

function ENT:DrawTranslucent()
    if self:GetNWBool("TBMG_Wreck", false) then return end
    render.SetMaterial(GlowMat)
    local side = self:GetNWBool("TBMG_Tanker", false) and 34 or 53

    -- Amber side clearance marker lights along bottom rail
    for _, mx in ipairs({ 138, 0, -168 }) do
        render.DrawSprite(self:LocalToWorld(Vector(mx,  side, 50)), 16, 16, Color(255, 175, 35, 200))
        render.DrawSprite(self:LocalToWorld(Vector(mx, -side, 50)), 16, 16, Color(255, 175, 35, 200))
    end

    -- Bright Red Rear Taillights & Upper Clearance Markers (+ synced Cab Turn Signals!)
    local cab = self:GetCabEnt()
    local sig = IsValid(cab) and cab:GetNWInt("TBMG_TurnSignal", 0) or 0
    local brk = IsValid(cab) and cab:GetNWBool("TBMG_Braking", false) or false
    local tSz = brk and 38 or 28
    render.DrawSprite(self:LocalToWorld(Vector(-197,  42, 52)), tSz, tSz, Color(255, 35, 30, brk and 250 or 225))
    render.DrawSprite(self:LocalToWorld(Vector(-197, -42, 52)), tSz, tSz, Color(255, 35, 30, brk and 250 or 225))
    if sig > 0 and (math.floor(CurTime() * 2.7) % 2 == 0) then
        local amb = Color(255, 168, 20, 245)
        if sig == 1 or sig == 3 then
            render.DrawSprite(self:LocalToWorld(Vector(-196,  49, 44)), 36, 36, amb)
        end
        if sig == 2 or sig == 3 then
            render.DrawSprite(self:LocalToWorld(Vector(-196, -49, 44)), 36, 36, amb)
        end
    end
    if self:GetNWBool("TBMG_Tanker", false) then return end
    for _, ry in ipairs({ -42, -10, 0, 10, 42 }) do
        render.DrawSprite(self:LocalToWorld(Vector(-196, ry, 148)), 16, 16, Color(255, 35, 30, 215))
    end
end
