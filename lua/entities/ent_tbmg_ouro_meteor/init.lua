AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- OUROBOROS DESTRUCTIBLE METEORITE (ent_tbmg_ouro_meteor)
--   • Spawned during Ouroboros's "Baptism of Meteorites" Fury Phases!
--   • Players can SHOOT & DESTROY meteorites before impact!
--   • Destroying any non-final meteorite restores HP & Suit Armor (SP) orbs,
--     faithful to the Echidna Wars DX wiki!
-- ============================================================================

local METEOR_MODEL = "models/Combine_Helicopter/helicopter_bomb01.mdl"

function ENT:Initialize()
    util.PrecacheModel(METEOR_MODEL)
    self:SetModel(METEOR_MODEL)
    self:PhysicsInitBox(Vector(-34, -34, -34), Vector(34, 34, 34))
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-34, -34, -34), Vector(34, 34, 34))
    self:SetCollisionGroup(COLLISION_GROUP_INTERACTIVE)
    self:DrawShadow(false)

    self:SetMaxHealth(42)
    self:SetHealth(42)
    self.StartPos = self:GetPos()
    self.Done = false
    if self:GetSpawnTime() <= 0 then
        self:SetSpawnTime(CurTime())
    end
    if self:GetFallDuration() <= 0 then
        self:SetFallDuration(2.25)
    end
end

function ENT:NotifyBoss()
    if self.NotifiedBoss then return end
    self.NotifiedBoss = true
    if self:GetIsFinalMeteor() and IsValid(self.OwnerBoss) and self.OwnerBoss.OnFinalMeteorDone then
        self.OwnerBoss:OnFinalMeteorDone()
    end
end

function ENT:OnTakeDamage(dmginfo)
    if self.Done then return end
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end

    self:SetHealth(self:Health() - dmg)
    self:EmitSound("physics/glass/glass_impact_bullet" .. math.random(1, 3) .. ".wav", 85, math.random(110, 130), 0.85)

    if self:Health() <= 0 then
        self:ShatterByPlayer(dmginfo:GetAttacker())
    end
end

function ENT:ShatterByPlayer(attacker)
    if self.Done then return end
    self.Done = true
    local pos = self:GetPos()

    sound.Play("physics/glass/glass_largesheet_break1.wav", pos, 92, math.random(105, 125), 0.95)
    local ef = EffectData()
    ef:SetOrigin(pos)
    ef:SetScale(2.5)
    util.Effect("cball_explode", ef, true, true)

    -- Wiki mechanic: destroying any meteorite EXCEPT the final meteor drops HP & Armor (SP) recovery orbs!
    if not self:GetIsFinalMeteor() then
        local healed = {}
        local function GrantOrb(ply)
            if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
            if healed[ply] then return end
            healed[ply] = true
            ply:SetHealth(math.min(ply:GetMaxHealth(), ply:Health() + 20))
            ply:SetArmor(math.min(100, ply:Armor() + 20))
            ply:EmitSound("items/battery_pickup.wav", 75, 120, 0.85)
        end
        if IsValid(attacker) and attacker:IsPlayer() then
            GrantOrb(attacker)
        end
        for _, ply in ipairs(player.GetAll()) do
            if IsValid(ply) and ply:Alive() and ply:GetPos():DistToSqr(self:GetTargetPos()) <= (360 * 360) then
                GrantOrb(ply)
            end
        end
    end

    self:NotifyBoss()
    SafeRemoveEntity(self)
end

function ENT:ImpactGround()
    if self.Done then return end
    self.Done = true
    local hitPos = self:GetTargetPos()
    local boss = IsValid(self.OwnerBoss) and self.OwnerBoss or self

    sound.Play("ambient/explosions/explode_4.wav", hitPos, 94, math.random(105, 125), 0.95)
    util.ScreenShake(hitPos, 9, 5, 0.6, 750)
    local ef = EffectData()
    ef:SetOrigin(hitPos + Vector(0, 0, 14))
    ef:SetScale(3.8)
    util.Effect("cball_explode", ef, true, true)

    for _, ent in ipairs(ents.FindInSphere(hitPos + Vector(0, 0, 28), 150)) do
        if IsValid(ent) and ent ~= self and ent ~= boss and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot()) then
            if not (TBMG_ECHIDNA and TBMG_ECHIDNA.ALL_CLASSES and TBMG_ECHIDNA.ALL_CLASSES[ent:GetClass()]) then
                local dmg = DamageInfo()
                dmg:SetDamage(self:GetIsFinalMeteor() and 34 or 26)
                dmg:SetDamageType(DMG_ENERGYBEAM)
                dmg:SetAttacker(boss)
                dmg:SetInflictor(self)
                ent:TakeDamageInfo(dmg)
                local push = ent:GetPos() - hitPos
                push.z = 0
                if push:LengthSqr() < 1 then push = Vector(1, 0, 0) end
                ent:SetVelocity(push:GetNormalized() * 290 + Vector(0, 0, 210))
            end
        end
    end

    self:NotifyBoss()
    SafeRemoveEntity(self)
end

function ENT:OnRemove()
    self:NotifyBoss()
end

function ENT:Think()
    if self.Done then return true end
    local now = CurTime()
    self:NextThink(now + 0.03)

    local dur = math.max(0.25, self:GetFallDuration())
    local frac = math.Clamp((now - self:GetSpawnTime()) / dur, 0, 1)
    local startPos = self.StartPos or (self:GetTargetPos() + Vector(0, 0, 680))
    local curPos = LerpVector(frac, startPos, self:GetTargetPos() + Vector(0, 0, 24))
    self:SetPos(curPos)
    self:SetAngles(Angle(now * 110, now * 165, 0))

    if frac >= 1.0 then
        self:ImpactGround()
    end
    return true
end
