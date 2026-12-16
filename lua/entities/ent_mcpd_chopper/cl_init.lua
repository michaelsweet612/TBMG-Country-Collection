include("shared.lua")

local GlowMat = Material("sprites/light_glow02_add")
local BeamMat = Material("effects/lamp_beam")

function ENT:Initialize()
    self:SetRenderBounds(Vector(-520, -520, -2400), Vector(520, 520, 320))
    self.Spotlight = nil
end

function ENT:OnRemove()
    self:StopSound("npc/attack_helicopter/aheli_crash_alert2.wav")
    self:StopSound("npc/attack_helicopter/aheli_rotor_loop1.wav")
    self:StopSound("npc/attack_helicopter/aheli_weapon_fire_loop3.wav")
    self:StopSound("npc/attack_helicopter/aheli_charge_up.wav")
    if IsValid(self.Spotlight) then
        self.Spotlight:Remove()
        self.Spotlight = nil
    end
end

function ENT:GetGunSpotlightOrigin()
    local attId = self:LookupAttachment("Spotlight")
    if not attId or attId <= 0 then attId = self:LookupAttachment("Muzzle") end
    if attId and attId > 0 then
        local att = self:GetAttachment(attId)
        if att and att.Pos then return att.Pos end
    end
    return self:LocalToWorld(Vector(128, 0, -56))
end

function ENT:GetTrackedAimPos()
    local tgt = self:GetPursuitTarget()
    if IsValid(tgt) then
        return tgt:WorldSpaceCenter()
    end
    local v = self:GetSpotlightTarget()
    if v and v:LengthSqr() > 1 then return v end
    return self:GetPos() + self:GetForward() * 400 - Vector(0, 0, 550)
end

function ENT:Think()
    local now      = CurTime()
    local pos      = self:GetPos()
    local flashRed = (math.floor(now * 6.5) % 2 == 0)

    -- 1. Bright Fuselage Emergency Red/Blue Strobe DynamicLight (visible high in the sky!)
    -- the flashing lights only light up the world when it is dark (they cost a lot of frames)
    local dark = TBMG_JEEP_BODY and TBMG_JEEP_BODY.IsDark and TBMG_JEEP_BODY.IsDark(self)
    local skyLight = dark and DynamicLight(self:EntIndex() + 14000)
    if skyLight then
        skyLight.pos        = self:LocalToWorld(Vector(0, flashRed and 75 or -75, -45))
        skyLight.r          = flashRed and 255 or 20
        skyLight.g          = 25
        skyLight.b          = flashRed and 25 or 255
        skyLight.brightness = 5.5
        skyLight.Decay      = 1000
        skyLight.Size       = 620
        skyLight.DieTime    = now + 0.14
    end

    -- 2. ULTRA-BRIGHT GROUND-PROJECTED RED & BLUE FLASHING LIGHTS (clearly visible on the ground below!)
    local gTr = dark and util.TraceLine({
        start  = pos - Vector(0, 0, 60),
        endpos = pos - Vector(0, 0, 2600),
        filter = { self },
        mask   = MASK_SOLID_BRUSHONLY,
    })
    if gTr and gTr.Hit then
        local groundLight = DynamicLight(self:EntIndex() + 15000)
        if groundLight then
            groundLight.pos        = gTr.HitPos + Vector(0, 0, 52)
            groundLight.r          = flashRed and 255 or 25
            groundLight.g          = 20
            groundLight.b          = flashRed and 25 or 255
            groundLight.brightness = 7.5
            groundLight.Decay      = 1000
            groundLight.Size       = 920
            groundLight.DieTime    = now + 0.14
        end
    end

    -- 3. Real Source ProjectedTexture Searchlight Spotlight Mounted Right on the Chin Gun!
    if not IsValid(self.Spotlight) then
        local pt = ProjectedTexture()
        if IsValid(pt) then
            pt:SetTexture("effects/flashlight001")
            pt:SetFOV(38)
            pt:SetNearZ(24)
            pt:SetFarZ(2800)
            pt:SetBrightness(6.8)
            pt:SetColor(Color(235, 245, 255))
            pt:SetEnableShadows(false)
            self.Spotlight = pt
        end
    end

    if IsValid(self.Spotlight) then
        local gunOrigin = self:GetGunSpotlightOrigin()
        local aimPos    = self:GetTrackedAimPos()
        local aimAng    = (aimPos - gunOrigin):Angle()
        self.Spotlight:SetPos(gunOrigin)
        self.Spotlight:SetAngles(aimAng)
        self.Spotlight:Update()
    end
end

function ENT:Draw()
    self:DrawModel()
end

function ENT:DrawTranslucent()
    local now      = CurTime()
    local flashRed = (math.floor(now * 6.5) % 2 == 0)

    -- 1. Huge Alternating RED & BLUE Emergency Strobe Sprites on Belly & Side Pods
    render.SetMaterial(GlowMat)
    if flashRed then
        render.DrawSprite(self:LocalToWorld(Vector(35,   78, -32)), 165, 165, Color(255, 35, 35, 255))
        render.DrawSprite(self:LocalToWorld(Vector(-60,  62, -26)), 130, 130, Color(255, 35, 35, 235))
        render.DrawSprite(self:LocalToWorld(Vector(0,     0, -68)), 155, 155, Color(255, 35, 35, 245))
    else
        render.DrawSprite(self:LocalToWorld(Vector(35,  -78, -32)), 165, 165, Color(35, 115, 255, 255))
        render.DrawSprite(self:LocalToWorld(Vector(-60, -62, -26)), 130, 130, Color(35, 115, 255, 235))
        render.DrawSprite(self:LocalToWorld(Vector(0,     0, -68)), 155, 155, Color(35, 115, 255, 245))
    end

    -- 2. Gun-Mounted Combine Searchlight Volumetric Cone Beam + Ground Spotlight Pool!
    local gunOrigin = self:GetGunSpotlightOrigin()
    local aimPos    = self:GetTrackedAimPos()
    local aimDir    = (aimPos - gunOrigin):GetNormalized()
    local beamTr    = util.TraceLine({
        start  = gunOrigin,
        endpos = gunOrigin + aimDir * 2400,
        filter = { self },
        mask   = MASK_SOLID_BRUSHONLY,
    })
    local hitPos = beamTr.Hit and beamTr.HitPos or (gunOrigin + aimDir * 1400)

    -- Bright searchlight lens flare on the chin gun
    render.DrawSprite(gunOrigin, 72, 72, Color(235, 248, 255, 245))

    -- Volumetric searchlight cone from gun to ground
    render.SetMaterial(BeamMat)
    render.StartBeam(2)
        render.AddBeam(gunOrigin, 22, 0.0, Color(215, 235, 255, 140))
        render.AddBeam(hitPos,   210, 1.0, Color(215, 235, 255, 18))
    render.EndBeam()

    -- Glowing spotlight halo where the gun beam hits the ground!
    if beamTr.Hit then
        render.SetMaterial(GlowMat)
        render.DrawSprite(hitPos + Vector(0, 0, 16), 240, 240, Color(220, 240, 255, 110))
    end
end
