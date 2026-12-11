include("shared.lua")

-- Verified VertexLitGeneric HL2 model materials (ZERO purple/black missing textures!)
local RockSandMat = Material("models/props_wasteland/rockgranite02a")
local BarnacleMat = Material("models/barnacle/barnacle_sheet")

function ENT:Initialize()
    self:SetRenderBounds(Vector(-90, -90, -20), Vector(90, 90, 160))
    self.MawModel   = nil
    self.MoundModel = nil
    self.Emitter    = ParticleEmitter(self:GetPos())
    self.NextDust   = 0
    self.LastPos    = self:GetPos()
end

function ENT:OnRemove()
    if IsValid(self.MawModel)   then self.MawModel:Remove()   end
    if IsValid(self.MoundModel) then self.MoundModel:Remove() end
    if self.Emitter then self.Emitter:Finish() end
end

function ENT:SpawnSandParticles(count, velMin, velMax, sizeMin, sizeMax)
    if not self.Emitter then
        self.Emitter = ParticleEmitter(self:GetPos())
    end
    if not self.Emitter then return end

    local basePos = self:GetPos() + Vector(0, 0, 4)
    for i = 1, count do
        local p = self.Emitter:Add("particle/smokesprites_000" .. math.random(1, 9), basePos + Vector(math.Rand(-26, 26), math.Rand(-26, 26), math.Rand(0, 6)))
        if p then
            p:SetVelocity(Vector(math.Rand(-72, 72), math.Rand(-72, 72), math.Rand(velMin, velMax)))
            p:SetDieTime(math.Rand(0.45, 0.90))
            p:SetStartAlpha(205)
            p:SetEndAlpha(0)
            p:SetStartSize(math.Rand(sizeMin, sizeMax))
            p:SetEndSize(math.Rand(sizeMax * 1.35, sizeMax * 2.0))
            p:SetRoll(math.Rand(0, 360))
            p:SetRollDelta(math.Rand(-2.5, 2.5))
            p:SetColor(214, 188, 138) -- Natural desert sand dust!
            p:SetGravity(Vector(0, 0, -240))
            p:SetAirResistance(55)
        end
    end
end

function ENT:Think()
    local now = CurTime()
    local st  = self:GetSandState()
    local pos = self:GetPos()
    local moved = pos:DistToSqr(self.LastPos or pos) > 9
    self.LastPos = pos

    if st == 0 and moved and now >= self.NextDust then
        -- Very subtle faint dust wisps while roaming underground!
        self.NextDust = now + 0.28
        self:SpawnSandParticles(1, 25, 55, 6, 12)
    elseif st == 1 and now >= self.NextDust then
        -- Active underground chase dust trail
        self.NextDust = now + 0.10
        self:SpawnSandParticles(2, 48, 95, 8, 16)
    elseif st == 2 and now >= self.NextDust then
        -- Intense pre-attack sand dust spray telegraph!
        self.NextDust = now + 0.05
        self:SpawnSandParticles(5, 110, 210, 14, 26)
    elseif st == 3 and now >= self.NextDust then
        -- Massive eruption sand burst on lunge!
        self.NextDust = now + 0.06
        self:SpawnSandParticles(6, 150, 290, 18, 34)
    elseif st == 5 and now >= self.NextDust then
        self.NextDust = now + 0.09
        self:SpawnSandParticles(3, 55, 110, 10, 20)
    end
end

function ENT:Draw()
    local emerge = self:GetEmergeFrac()

    -- COMPLETE UNDERGROUND STEALTH! When burrowed/hidden, draw NOTHING so prey cannot see a telltale orb!
    if emerge <= 0.03 then return end

    local now  = CurTime()
    local pos  = self:GetPos()
    local open = self:GetMouthOpen()

    -- 1. Subtle sandy eruption collar ONLY while emerging out of the ground (uses valid VertexLitGeneric material!)
    if not IsValid(self.MoundModel) then
        self.MoundModel = ClientsideModel("models/hunter/misc/sphere075x075.mdl", RENDERGROUP_OPAQUE)
        if IsValid(self.MoundModel) then self.MoundModel:SetNoDraw(true) end
    end
    if IsValid(self.MoundModel) then
        local moundScale = 1.25 + emerge * 0.72
        local moundZ     = 0.22 + emerge * 0.22
        local m = Matrix()
        m:Scale(Vector(moundScale, moundScale, moundZ))
        self.MoundModel:EnableMatrix("RenderMultiply", m)
        self.MoundModel:SetPos(pos + Vector(0, 0, -2))
        self.MoundModel:SetAngles(Angle(0, 0, 0))
        render.MaterialOverride(RockSandMat)
        render.SetColorModulation(0.84, 0.74, 0.54) -- Warm sandy-tan rock/dirt blend
        self.MoundModel:DrawModel()
        render.SetColorModulation(1, 1, 1)
        render.MaterialOverride(nil)
    end

    -- 2. Giant Sand-Tinted Barnacle Maw erupting UPWARD out of the sand (pitch 180 points teeth straight UP!)
    if not IsValid(self.MawModel) then
        self.MawModel = ClientsideModel("models/barnacle.mdl", RENDERGROUP_OPAQUE)
        if IsValid(self.MawModel) then self.MawModel:SetNoDraw(true) end
    end
    if IsValid(self.MawModel) then
        local chewPulse = self:GetIsChewing() and (1.0 + math.sin(now * 14) * 0.14) or 1.0
        local wide      = (1.85 + open * 0.65) * chewPulse
        local tall      = (1.65 + emerge * 0.75)

        local m = Matrix()
        m:Scale(Vector(wide, wide, tall))
        self.MawModel:EnableMatrix("RenderMultiply", m)
        local zHeight = Lerp(emerge, -46, 52)
        self.MawModel:SetPos(pos + Vector(0, 0, zHeight))
        self.MawModel:SetAngles(Angle(180, self:GetAngles().y, 0))

        render.MaterialOverride(BarnacleMat)
        render.SetColorModulation(0.86, 0.73, 0.52) -- Slimy sandy-tan predatory flesh!
        self.MawModel:DrawModel()
        render.SetColorModulation(1, 1, 1)
        render.MaterialOverride(nil)
    end
end
