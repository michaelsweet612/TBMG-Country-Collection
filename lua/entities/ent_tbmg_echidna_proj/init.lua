AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

local PROJ_SPEC = {
    [1]  = { dmg = 9,  grav = 560, rad = 16, life = 3.2, dmgType = DMG_ACID,   snd = "physics/flesh/flesh_squishy_impact_hard2.wav" },
    [2]  = { dmg = 14, grav = 680, rad = 18, life = 3.2, dmgType = DMG_CRUSH,  snd = "physics/concrete/rock_impact_hard2.wav" },
    [3]  = { dmg = 16, grav = 0,   rad = 22, life = 3.5, dmgType = DMG_SLASH,  snd = "weapons/crossbow/hit1.wav", shootable = true },
    [4]  = { dmg = 15, grav = 0,   rad = 18, life = 3.2, dmgType = DMG_ENERGYBEAM, snd = "weapons/physcannon/energy_disintegrate4.wav" },
    [5]  = { dmg = 10, grav = 0,   rad = 22, life = 4.2, dmgType = DMG_SHOCK,  snd = "ambient/energy/zap5.wav", homing = true },
    [6]  = { dmg = 8,  grav = 90,  rad = 20, life = 2.6, dmgType = DMG_GENERIC, snd = "physics/flesh/flesh_squishy_impact_hard4.wav" },
    [7]  = { dmg = 12, grav = 280, rad = 18, life = 3.2, dmgType = DMG_POISON, snd = "npc/antlion_grub/squashed.wav" },
    [8]  = { dmg = 13, grav = 540, rad = 24, life = 3.4, dmgType = DMG_CLUB,   snd = "physics/surfaces/underwater_impact_bullet2.wav" },
    [9]  = { dmg = 14, grav = 520, rad = 26, life = 3.6, dmgType = DMG_CLUB,   snd = "ambient/water/water_splash2.wav" },
    [10] = { dmg = 0,  grav = 0,   rad = 44, life = 18.0, pickup = true },
}

function ENT:Initialize()
    self:SetModel("models/hunter/misc/sphere025x025.mdl")
    self:SetNoDraw(false)
    self:DrawShadow(false)
    local kind = self:GetProjKind()
    local spec = PROJ_SPEC[kind] or PROJ_SPEC[1]
    self.Spec = spec
    self.Vel = self.InitVel or Vector(0, 0, 0)
    self.DieAt = CurTime() + spec.life
    self.SpawnZ = self:GetPos().z

    if spec.shootable then
        self:PhysicsInitBox(Vector(-14, -14, -14), Vector(14, 14, 14))
        self:SetSolid(SOLID_BBOX)
        self:SetCollisionBounds(Vector(-14, -14, -14), Vector(14, 14, 14))
        self:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
        self:SetHealth(12)
        self:SetMaxHealth(12)
    else
        self:SetSolid(SOLID_NONE)
    end
    self:SetMoveType(MOVETYPE_NONE)
end

-- Queen Harpy's razor feathers can be shot or slashed out of the sky! (100% wiki accurate!)
function ENT:OnTakeDamage(dmginfo)
    if not (self.Spec and self.Spec.shootable) then return end
    self:SetHealth(self:Health() - dmginfo:GetDamage())
    if self:Health() <= 0 then
        local ef = EffectData()
        ef:SetOrigin(self:GetPos())
        ef:SetScale(1.0)
        util.Effect("Sparks", ef, true, true)
        self:EmitSound("physics/glass/glass_impact_bullet1.wav", 68, 145, 0.7)
        SafeRemoveEntity(self)
    end
end

function ENT:ApplyHitEffects(ent, hitPos)
    local kind = self:GetProjKind()
    local spec = self.Spec
    local owner = self:GetProjOwner()

    if spec.snd then
        self:EmitSound(spec.snd, 76, math.random(95, 118), 0.85)
    end

    if IsValid(ent) then
        local dmg = DamageInfo()
        dmg:SetDamage((self.ProjOpts and self.ProjOpts.dmg) or spec.dmg)
        dmg:SetDamageType(spec.dmgType or DMG_GENERIC)
        dmg:SetAttacker(IsValid(owner) and owner or self)
        dmg:SetInflictor(self)
        dmg:SetDamagePosition(hitPos)
        ent:TakeDamageInfo(dmg)

        if kind == 1 then
            -- Lambda saliva: Slimy slow!
            if ent:IsPlayer() then TBMG_ECHIDNA.ApplySlimyDebuff(ent, 3.8) end
        elseif kind == 5 then
            -- Lamia Mage homing pink-violet Grab Spell: snare + reel!
            if ent:IsPlayer() then
                TBMG_ECHIDNA.ApplySnareDebuff(ent, owner, 2.4, "ARCANE GRAB SPELL!")
            end
        elseif kind == 6 then
            -- Arachne Web Shot: sticky silk snare + reel!
            if ent:IsPlayer() then
                TBMG_ECHIDNA.ApplySnareDebuff(ent, owner, 2.5, "SPIDER WEB SNARE!")
            end
        elseif kind == 7 then
            -- Cybele Venom Spit: authentic Poison DoT down to 1 HP!
            if ent:IsPlayer() then
                TBMG_ECHIDNA.ApplyPoisonDebuff(ent, owner, 7.5)
            end
        elseif kind == 8 or kind == 9 then
            -- Dryad Mud & Undine Water: Slimy slow + pull victim inward toward caster!
            if ent:IsPlayer() then
                TBMG_ECHIDNA.ApplySlimyDebuff(ent, kind == 9 and 4.0 or 3.2)
            end
            if IsValid(owner) and not owner.IsDead then
                local pull = owner:GetPos() - ent:GetPos()
                pull.z = 0
                if pull:LengthSqr() > 64 then
                    ent:SetVelocity(pull:GetNormalized() * (kind == 9 and 290 or 230) + Vector(0, 0, 95))
                end
            end
        end
    end

    local ef = EffectData()
    ef:SetOrigin(hitPos)
    ef:SetScale(kind == 2 and 2.2 or 1.4)
    util.Effect((kind == 4 or kind == 5) and "Sparks" or "watersplash", ef, true, true)
    SafeRemoveEntity(self)
end

function ENT:Think()
    local now = CurTime()
    local dt = 0.04
    self:NextThink(now + dt)

    if now >= self.DieAt then
        SafeRemoveEntity(self)
        return true
    end

    local kind = self:GetProjKind()
    local spec = self.Spec
    local pos = self:GetPos()

    -- Kind 10: Delta +15 HP green recovery orb pickup!
    if spec.pickup then
        local bobZ = self.SpawnZ + math.sin(now * 4.2) * 5.0
        self:SetPos(Vector(pos.x, pos.y, bobZ))
        for _, ply in ipairs(player.GetAll()) do
            if IsValid(ply) and ply:Alive() and ply:Health() < ply:GetMaxHealth() then
                if ply:GetPos():DistToSqr(pos) <= (58 * 58) then
                    ply:SetHealth(math.min(ply:GetMaxHealth(), ply:Health() + 15))
                    ply:EmitSound("items/medshot4.wav", 72, 125, 0.85)
                    SafeRemoveEntity(self)
                    return true
                end
            end
        end
        return true
    end

    local owner = self:GetProjOwner()

    -- Homing logic for Lamia Mage's pink-violet Grab Spell Orb (kind 5)!
    if spec.homing then
        local tgt = self.ProjOpts and self.ProjOpts.target
        if IsValid(tgt) and ((tgt:IsPlayer() and tgt:Alive()) or ((tgt:IsNPC() or tgt:IsNextBot()) and tgt:Health() > 0)) then
            local want = ((tgt:GetPos() + Vector(0, 0, 38)) - pos):GetNormalized() * 345
            self.Vel = LerpVector(dt * 4.6, self.Vel, want)
        end
    end

    -- Ground-hugging sweep wave mode (Dryad/Undine ground waves!)
    local isGroundWave = self.ProjOpts and self.ProjOpts.groundWave
    if isGroundWave then
        local nextP = pos + self.Vel * dt
        local gz, hitG = TBMG_ECHIDNA.GetGroundZ(self, nextP, 90, 200)
        if hitG then nextP.z = gz + 16 end
        self:SetPos(nextP)
        self:SetAngles(self.Vel:Angle())
    else
        self.Vel.z = self.Vel.z - (spec.grav or 0) * dt
        local nextP = pos + self.Vel * dt
        local tr = util.TraceLine({
            start  = pos,
            endpos = nextP,
            filter = { self, owner },
            mask   = MASK_SOLID_BRUSHONLY,
        })
        if tr.Hit then
            self:ApplyHitEffects(nil, tr.HitPos)
            return true
        end
        self:SetPos(nextP)
        if self.Vel:LengthSqr() > 4 then
            self:SetAngles(self.Vel:Angle())
        end
    end

    -- Check hits against players & non-Echidna NPCs
    local curPos = self:GetPos()
    local hitRad = spec.rad or 20
    for _, ent in ipairs(ents.FindInSphere(curPos, hitRad + 16)) do
        if IsValid(ent) and ent ~= self and ent ~= owner then
            if (ent:IsPlayer() and ent:Alive() and ent:GetMoveType() ~= MOVETYPE_NOCLIP)
                or ((ent:IsNPC() or ent:IsNextBot()) and ent:Health() > 0 and not TBMG_ECHIDNA.ALL_CLASSES[ent:GetClass()])
            then
                self:ApplyHitEffects(ent, curPos)
                return true
            end
        end
    end

    return true
end
