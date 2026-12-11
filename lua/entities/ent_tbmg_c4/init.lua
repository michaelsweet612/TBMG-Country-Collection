AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

function ENT:Initialize()
    self:SetModel("models/weapons/w_slam.mdl")
    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetUseType(SIMPLE_USE)

    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:Wake()
        phys:SetMass(12)
    end

    self:SetArmed(false)
    self:SetDetonateTime(0)
    self.NextBeepTime = 0
    self.Detonated    = false
end

function ENT:Use(activator)
    if self.Detonated or self:GetArmed() then return end
    if IsValid(activator) and activator:IsPlayer() then
        self.ArmingPlayer = activator
    end
    self:SetArmed(true)
    self:SetDetonateTime(CurTime() + 5.0)
    self.NextBeepTime = CurTime()
    self:EmitSound("buttons/button17.wav", 84, 115, 0.95, CHAN_AUTO)
    if IsValid(activator) and activator:IsPlayer() and TBMG_NotifyEvent then
        TBMG_NotifyEvent(activator, "[C4 Explosive] Armed! 5.0 seconds until detonation — STAND BACK!")
    end
end

function ENT:Detonate(attacker)
    if self.Detonated then return end
    self.Detonated = true

    local pos = self:GetPos()
    local owner = IsValid(attacker) and attacker or (IsValid(self.ArmingPlayer) and self.ArmingPlayer or (IsValid(self.TBMG_Owner) and self.TBMG_Owner or self))

    local fx = EffectData()
    fx:SetOrigin(pos)
    fx:SetScale(2.0)
    fx:SetMagnitude(18)
    util.Effect("Explosion", fx, true, true)

    self:EmitSound("ambient/explosions/explode_4.wav", 115, math.random(94, 106), 1.0, CHAN_WEAPON)
    util.ScreenShake(pos, 18, 9, 1.8, 1200)
    util.BlastDamage(self, owner, pos, 360, 260)
    util.Decal("Scorch", pos + Vector(0, 0, 12), pos - Vector(0, 0, 48), self)

    -- Alert nearby MCPD police if C4 police alerts are enabled!
    local cvAlert = GetConVar("tbmg_c4_alerts_police")
    if (not cvAlert or cvAlert:GetBool()) and IsValid(owner) and owner:IsPlayer() and owner:Alive() then
        local sawBlast = false
        for _, cop in ipairs(ents.FindByClass("npc_metropolice")) do
            if IsValid(cop) and cop:Health() > 0 and cop.IsMCPDUnit and cop:GetPos():DistToSqr(pos) <= (1600 * 1600) then
                sawBlast = true
                break
            end
        end
        if sawBlast and MCPD_POLICE and MCPD_POLICE.ReportSnitchCrime then
            MCPD_POLICE.ReportSnitchCrime(owner, pos, self, false, "Detonating an illegal C4 explosive charge!", 3, true)
        end
    end

    self:Remove()
end

function ENT:OnTakeDamage(dmginfo)
    if self.Detonated then return end
    self:Detonate(dmginfo:GetAttacker())
end

function ENT:Think()
    if self.Detonated or not self:GetArmed() then
        self:NextThink(CurTime() + 0.15)
        return true
    end

    local now  = CurTime()
    local left = self:GetDetonateTime() - now
    if left <= 0 then
        self:Detonate(self.ArmingPlayer)
        return true
    end

    if now >= (self.NextBeepTime or 0) then
        local interval = math.Clamp(left * 0.16, 0.08, 0.72)
        self.NextBeepTime = now + interval
        local pitch = math.Clamp(105 + (5.0 - left) * 14, 105, 180)
        self:EmitSound("buttons/blip1.wav", 86, pitch, 0.95, CHAN_ITEM)
    end

    self:NextThink(now + 0.05)
    return true
end
