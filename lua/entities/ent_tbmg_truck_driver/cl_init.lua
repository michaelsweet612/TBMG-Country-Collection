include("shared.lua")

-- SEMI TRACTOR (client). The truck is the entity's own compiled model; paint is a
-- model skin and the ram bar is a bodygroup. +X = nose, +Y = left, +Z = up.

local GlowMat = Material("sprites/light_glow02_add")

local DRIVER_MODELS = {
    "models/player/group01/male_01.mdl",
    "models/player/group01/male_02.mdl",
    "models/player/group01/male_04.mdl",
    "models/player/group01/male_07.mdl",
    "models/player/group01/male_08.mdl",
    "models/player/group01/male_09.mdl",
}

function ENT:Initialize()
    self.IsTBMGTruckPart = true
    self:SetRenderBounds(Vector(-140, -76, -12), Vector(176, 76, 172))
    self.NextSmokePuff = 0
end

function ENT:OnRemove()
    if IsValid(self.DriverMdl) then self.DriverMdl:Remove() end
end

function ENT:Draw()
    if not (TBMG_JEEP_BODY and TBMG_JEEP_BODY.Draw) then self:DrawModel() return end

    local spd = self:GetCabSpeed()
    local now = CurTime()
    local idx = math.Clamp(self:GetDriverVariant(), 1, #DRIVER_MODELS)

    TBMG_JEEP_BODY.Draw(self, "semi_civ", {
        skin        = math.Clamp(self:GetPaintStyle(), 1, #TBMG_TRUCK_PAINTS) - 1,
        driverModel = DRIVER_MODELS[idx],
        hasDriver   = (not self:GetDriverDead()) and self:GetDriverPresent(),
        steer       = self:GetSteerAngle() * 28,
        speed       = spd,
        bull        = not self:GetIsPeaceful(),
    })

    -- Subtle diesel exhaust smoke puff from the twin stacks
    if now >= (self.NextSmokePuff or 0) and math.abs(spd) > 40 then
        local hornBoost = now < (self:GetHornUntil() or 0)
        self.NextSmokePuff = now + (hornBoost and 0.08 or 0.18)
        local emitter = ParticleEmitter(self:GetPos())
        if emitter then
            for _, sideY in ipairs({ 48.5, -48.5 }) do
                local p = emitter:Add("particle/smokesprites_000" .. math.random(1, 6), self:LocalToWorld(Vector(-40, sideY, 160)))
                if p then
                    p:SetVelocity(Vector(math.Rand(-18, 18), math.Rand(-18, 18), math.Rand(65, 115)))
                    p:SetDieTime(math.Rand(0.7, 1.25))
                    p:SetStartAlpha(hornBoost and 120 or 75)
                    p:SetEndAlpha(0)
                    p:SetStartSize(7)
                    p:SetEndSize(28)
                    p:SetColor(38, 38, 42)
                end
            end
            emitter:Finish()
        end
    end
end

function ENT:DrawTranslucent()
    if self:GetNWBool("TBMG_Wreck", false) then return end
    render.SetMaterial(GlowMat)
    local honking = CurTime() < (self:GetHornUntil() or 0)
    local headSz  = honking and 54 or 38

    local engineRunning = ((not self:GetDriverDead()) and self:GetDriverPresent()) or self:GetNWBool("TBMG_PlayerDriven", false)
    -- Bright Dual Semi Headlights (off when parked empty or driver is dead)
    if engineRunning then
        render.DrawSprite(self:LocalToWorld(Vector(132,  38, 44)), headSz, headSz, Color(255, 248, 215, 235))
        render.DrawSprite(self:LocalToWorld(Vector(132, -38, 44)), headSz, headSz, Color(255, 248, 215, 235))
    end

    -- 5 Classic Amber Cab Roof Clearance Marker Lights
    local ambSz = honking and 24 or 16
    for _, my in ipairs({ -36, -18, 0, 18, 36 }) do
        render.DrawSprite(self:LocalToWorld(Vector(61.5, my, 124.4)), ambSz, ambSz, Color(255, 175, 35, 220))
    end

    -- Rear Frame Red Tail/Marker Lights
    local braking = self:GetNWBool("TBMG_Braking", false)
    local tSz = braking and 34 or 22
    render.DrawSprite(self:LocalToWorld(Vector(-122,  31, 36)), tSz, tSz, Color(255, 35, 30, braking and 245 or 195))
    render.DrawSprite(self:LocalToWorld(Vector(-122, -31, 36)), tSz, tSz, Color(255, 35, 30, braking and 245 or 195))

    -- Blinking Amber Front & Side Turn Signals (+Y = LEFT, -Y = RIGHT)
    local sig = self:GetNWInt("TBMG_TurnSignal", 0)
    if sig > 0 and (math.floor(CurTime() * 2.7) % 2 == 0) then
        local amb = Color(255, 168, 20, 245)
        if sig == 1 or sig == 3 then
            render.DrawSprite(self:LocalToWorld(Vector(130,  47, 44)), 34, 34, amb)
            render.DrawSprite(self:LocalToWorld(Vector( 70,  46, 48)), 24, 24, amb)
        end
        if sig == 2 or sig == 3 then
            render.DrawSprite(self:LocalToWorld(Vector(130, -47, 44)), 34, 34, amb)
            render.DrawSprite(self:LocalToWorld(Vector( 70, -46, 48)), 24, 24, amb)
        end
    end
end
