AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

util.AddNetworkString("TBMG_C4_Boom")

local DOOR_CLASSES = {
    prop_door_rotating = true,
    func_door_rotating = true,
    func_door          = true,
}

local function ShoveBarricadeProps(origin, inwardDir, power)
    for _, ent in ipairs(ents.FindInSphere(origin, 130)) do
        if IsValid(ent) and (ent:GetClass() == "prop_physics" or ent:GetClass() == "prop_physics_multiplayer") then
            local phys = ent:GetPhysicsObject()
            if IsValid(phys) then
                if not phys:IsMotionEnabled() then
                    phys:EnableMotion(true)
                end
                phys:Wake()
                phys:SetVelocity(inwardDir * power + Vector(math.Rand(-80, 80), math.Rand(-80, 80), 190))
                phys:AddAngleVelocity(VectorRand() * 260)
            end
        end
    end
end

function ENT:Initialize()
    local mdl = util.IsValidModel("models/weapons/w_c4_planted.mdl")
        and "models/weapons/w_c4_planted.mdl"
        or "models/Items/combine_rifle_ammo01.mdl"
    self:SetModel(mdl)
    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetCollisionGroup(COLLISION_GROUP_WEAPON)

    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:EnableMotion(false)
    end

    self.Detonated = false
    self.NextBeep  = CurTime() + 1.1
    self:SetNWBool("TBMG_C4Armed", true)
    self:SetNWBool("TBMG_C4Triggered", false)
end

function ENT:Think()
    if self.Detonated then return end
    local now = CurTime()
    if now >= (self.NextBeep or 0) then
        local trig = self:GetNWBool("TBMG_C4Triggered", false)
        self:EmitSound("buttons/blip1.wav", trig and 88 or 66, trig and 155 or 108)
        self.NextBeep = now + (trig and 0.14 or 1.45)
    end
    self:NextThink(now + 0.08)
    return true
end

function ENT:OnTakeDamage(dmg)
    if self.Detonated then return end
    if dmg:GetDamage() >= 10 then
        self:Detonate(dmg:GetAttacker())
    end
end

function ENT:BlastDoor(door, attacker)
    if not IsValid(door) then return end

    local c4Pos = self:GetPos()
    local inward = self.SurfaceNormal and (-self.SurfaceNormal) or (door:WorldSpaceCenter() - c4Pos):GetNormalized()
    inward.z = 0
    if inward:LengthSqr() < 0.01 then inward = Vector(1, 0, 0) else inward:Normalize() end

    -- Bank Security / Vault Doors: physically BLOW THE DOOR OFF its hinges + instant Bank Alarm + instant 5 Stars!
    if TBMG_BANK_HEIST and TBMG_BANK_HEIST.IsBankSecurityDoor and TBMG_BANK_HEIST.IsBankSecurityDoor(door) then
        TBMG_BANK_HEIST.OnBankDoorBlown(door, attacker, c4Pos, inward)
        ShoveBarricadeProps(door:WorldSpaceCenter(), inward, 620)
        return
    end

    door.TBMG_PlayerLocked = false
    door.TBMG_SiegeBreachedUntil = CurTime() + 50
    door.TBMG_BreachedUntil = CurTime() + 50
    door:Fire("Unlock")

    -- Create brief activator reference on the C4 side so OpenAwayFrom always swings inward!
    local refEnt = self
    if door:GetClass() == "prop_door_rotating" then
        door:Fire("SetSpeed", "920")
        door:Fire("OpenAwayFrom", "!activator", 0, refEnt, refEnt)
        timer.Simple(2.5, function()
            if IsValid(door) then
                door:Fire("SetSpeed", "100")
            end
        end)
    else
        door:Fire("Open", "", 0, refEnt, refEnt)
    end

    ShoveBarricadeProps(door:WorldSpaceCenter(), inward, 580)
end

function ENT:Detonate(overrideAttacker)
    if self.Detonated then return end
    self.Detonated = true

    local pos = self:GetPos()
    local normal = self.SurfaceNormal or Vector(0, 0, 1)
    local attacker = IsValid(overrideAttacker) and overrideAttacker or (IsValid(self.Planter) and self.Planter or self)

    -- Breach attached door or any nearby door
    local blastedDoors = {}
    if IsValid(self.AttachedDoor) and DOOR_CLASSES[self.AttachedDoor:GetClass()] then
        blastedDoors[self.AttachedDoor] = true
        self:BlastDoor(self.AttachedDoor, attacker)
    end
    for _, ent in ipairs(ents.FindInSphere(pos, 96)) do
        if IsValid(ent) and DOOR_CLASSES[ent:GetClass()] and not blastedDoors[ent] then
            blastedDoors[ent] = true
            self:BlastDoor(ent, attacker)
        end
    end

    -- Audio & shockwave
    sound.Play("ambient/explosions/explode_4.wav", pos, 118, 102, 1.0)
    sound.Play("weapons/explode3.wav", pos, 116, 94, 1.0)
    sound.Play("physics/concrete/concrete_break2.wav", pos, 98, 88, 0.9)
    util.ScreenShake(pos, 20, 14, 1.5, 1100)

    local ed = EffectData()
    ed:SetOrigin(pos)
    ed:SetNormal(normal)
    ed:SetScale(3.2)
    ed:SetMagnitude(6)
    util.Effect("Explosion", ed, true, true)
    util.Effect("cball_explode", ed, true, true)
    util.Effect("ManhackSparks", ed, true, true)

    net.Start("TBMG_C4_Boom")
        net.WriteVector(pos)
        net.WriteVector(normal)
    net.Broadcast()

    -- Powerful breaching blast damage (280 dmg, 320u radius)
    util.BlastDamage(self, attacker, pos, 320, 280)

    -- Push nearby physics props
    ShoveBarricadeProps(pos, -normal, 520)

    -- Update planter's tracked list
    if IsValid(self.Planter) and self.Planter._TBMG_PlantedC4 then
        for i = #self.Planter._TBMG_PlantedC4, 1, -1 do
            if self.Planter._TBMG_PlantedC4[i] == self then
                table.remove(self.Planter._TBMG_PlantedC4, i)
            end
        end
        local wep = self.Planter:GetWeapon("weapon_tbmg_c4")
        if IsValid(wep) and wep.SyncPlantedCount then
            wep:SyncPlantedCount()
        end
    end

    self:Remove()
end
