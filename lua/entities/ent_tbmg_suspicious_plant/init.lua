AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- SUSPICIOUS PLANT (Walk-In Mimic Ambush Bush!)
-- Looks identical to a Normal Plant bush — completely innocuous until a player
-- walks inside trying to hide, causing it to IMMEDIATELY snap shut & consume them!
-- ============================================================================

local TRAP_RADIUS = 48

function ENT:SpawnFunction(ply, tr, ClassName)
    if not tr.Hit then return end
    local ent = ents.Create(ClassName)
    ent:SetPos(tr.HitPos)
    ent:SetAngles(Angle(0, ply:EyeAngles().y + 180, 0))
    ent:Spawn()
    ent:Activate()
    return ent
end

function ENT:SnapToFloor()
    local pos = self:GetPos()
    local me = self
    local function floorFilter(e)
        return e ~= me and not e:IsPlayer() and not TBMG_IsNPC(e)
    end
    for _, zOff in ipairs({ 64, 140, 240 }) do
        local tr = util.TraceLine({
            start  = Vector(pos.x, pos.y, pos.z + zOff),
            endpos = Vector(pos.x, pos.y, pos.z - 256),
            filter = floorFilter,
            mask   = MASK_SOLID,
        })
        if tr.Hit and not tr.StartSolid then
            self:SetPos(tr.HitPos)
            return
        end
    end
end

function ENT:Initialize()
    self.IsGiantBarnacle    = true
    self.IsSuspiciousPlant  = true
    self.IsDead             = false
    self.PrintName          = "Suspicious Bush"
    self.SwallowedLarge     = {}
    self.SwallowedHeadcrabs = {}
    self.Stomach            = nil
    self.CooldownUntil      = CurTime() + 1.8

    self:SetModel("models/props_foliage/shrub_01a.mdl")
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-38, -38, 0), Vector(38, 38, 68))
    self:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE) -- Non-solid walk-in bush just like Normal Plant!
    self:DrawShadow(true)
    self:SetMaxHealth(360)
    self:SetHealth(360)
    self:SetNWBool("BG_OptEatNPCs", true)
    self:SetAmbushEnd(0)
    self:SetBellyFullness(0)
    self:SetPunchFlinchEnd(0)

    self:SnapToFloor()
    timer.Simple(0, function()
        if IsValid(self) and not self.IsDead then
            self:SnapToFloor()
        end
    end)

    self:CreateStomachChamber()
end

function ENT:CreateStomachChamber()
    if IsValid(self.Stomach) then return self.Stomach end
    local stomach = ents.Create("ent_barnacle_stomach")
    if not IsValid(stomach) then return nil end
    local chamberPos = stomach:FindSafeChamberPos(self:GetPos())
    stomach:SetPos(chamberPos)
    stomach:SetAngles(Angle(0, 0, 0))
    stomach:Spawn()
    stomach:Activate()
    stomach:SetOwnerBarnacle(self)
    self.Stomach = stomach
    self:SetStomachEnt(stomach)
    return stomach
end

function ENT:PruneSwallowedLists()
    for ent, _ in pairs(self.SwallowedLarge) do
        local ok = IsValid(ent) and ((ent:IsPlayer() and ent:Alive()) or (TBMG_IsNPC(ent) and ent:Health() > 0))
        if not ok then self.SwallowedLarge[ent] = nil end
    end
end

function ENT:GetCapacityCounts()
    self:PruneSwallowedLists()
    return table.Count(self.SwallowedLarge), 0
end

function ENT:HasCapacityFor(ent)
    if not IsValid(ent) then return false end
    local large = self:GetCapacityCounts()
    return large < 3
end

function ENT:RegisterSwallowedVictim(ent)
    if not IsValid(ent) then return end
    self.SwallowedLarge[ent] = true
    self:SetBellyFullness(math.Clamp(table.Count(self.SwallowedLarge) / 3, 0, 1))
end

function ENT:UnregisterSwallowedVictim(ent)
    self.SwallowedLarge[ent] = nil
    self:SetBellyFullness(math.Clamp(table.Count(self.SwallowedLarge) / 3, 0, 1))
    if table.Count(self.SwallowedLarge) == 0 and IsValid(self.Stomach) then
        self.Stomach:SetChewing(false)
    end
end

function ENT:GetAllSwallowed()
    self:PruneSwallowedLists()
    local list = {}
    for ent, _ in pairs(self.SwallowedLarge) do list[#list + 1] = ent end
    return list
end

function ENT:GetSpitOutTransform()
    local fwd = self:GetForward()
    local exitPos = self:GetPos() + fwd * 95 + Vector(0, 0, 26)
    local tr = util.TraceHull({
        start  = self:GetPos() + Vector(0, 0, 42),
        endpos = exitPos,
        mins   = Vector(-16, -16, 0),
        maxs   = Vector(16, 16, 72),
        filter = { self },
        mask   = MASK_PLAYERSOLID,
    })
    if tr.Hit then exitPos = tr.HitPos - fwd * 18 end
    return exitPos, fwd * 300 + Vector(0, 0, 190)
end

function ENT:OnVictimPunch()
    self:SetPunchFlinchEnd(CurTime() + 0.35)
end

function ENT:OnVictimEscaped()
    self.CooldownUntil = CurTime() + 1.2
    self:SetAmbushEnd(CurTime() + 1.0)
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    self:SetHealth(self:Health() - dmginfo:GetDamage())
    self:SetPunchFlinchEnd(CurTime() + 0.25)
    self:SetAmbushEnd(CurTime() + 1.2)
    if self:Health() <= 0 then
        self.IsDead = true
        for _, v in ipairs(self:GetAllSwallowed()) do
            BARNACLE_GIANT.ReleaseAnyVictim(v, false, false)
        end
        if IsValid(self.Stomach) then self.Stomach:Remove() end
        self:EmitSound("npc/barnacle/barnacle_die1.wav", 90, 92, 1.0, CHAN_VOICE)
        self:Remove()
    end
end

function ENT:OnRemove()
    for _, v in ipairs(self:GetAllSwallowed()) do
        BARNACLE_GIANT.ReleaseAnyVictim(v, false, false)
    end
    if IsValid(self.Stomach) then self.Stomach:Remove() end
end

function ENT:Think()
    if self.IsDead then return end
    local now = CurTime()
    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then
        self:NextThink(now + 0.25)
        return true
    end
    local pos = self:GetPos()

    if now >= (self.CooldownUntil or 0) then
        local r2 = TRAP_RADIUS * TRAP_RADIUS
        for _, ply in ipairs(player.GetAll()) do
            if IsValid(ply) and ply:Alive()
                and BARNACLE_GIANT and BARNACLE_GIANT.CanGrabPlayer(ply, self)
                and Vector(ply:GetPos().x - pos.x, ply:GetPos().y - pos.y, 0):LengthSqr() <= r2
                and math.abs(ply:GetPos().z - pos.z) <= 56
            then
                if not BARNACLE_GIANT.IsPlayerEatingEnabled() then
                    -- Global Eating OFF -> snap shut & BITE player for 50 damage + launch out!
                    self:SetAmbushEnd(now + 1.1)
                    self.CooldownUntil = now + 1.8
                    self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 94, math.random(84, 96), 1.0, CHAN_WEAPON)
                    local away = ply:GetPos() - pos
                    away.z = 0
                    if away:LengthSqr() < 4 then away = self:GetForward() else away:Normalize() end
                    local dmg = DamageInfo()
                    dmg:SetDamage(50)
                    dmg:SetDamageType(DMG_SLASH)
                    dmg:SetAttacker(self)
                    dmg:SetInflictor(self)
                    dmg:SetDamagePosition(ply:WorldSpaceCenter())
                    ply:TakeDamageInfo(dmg)
                    if ply:Alive() then
                        ply:SetVelocity(away * 340 + Vector(0, 0, 195))
                        ply:ViewPunch(Angle(-10, math.Rand(-8, 8), 0))
                    end
                    if TBMG_SendNotice then
                        TBMG_SendNotice(ply, "[Suspicious Bush] IT WAS A TRAP!! The ambush bush snapped shut and bit you for 50 damage!", "255,115,95", 2.8)
                    end
                    BARNACLE_GIANT.EmitCaption(self, "[Ambush bush snap & crunch]", 2.4, 1200, "255,115,95", "susp_bite", 0.5)
                    break
                end

                -- Player tried to hide inside the Suspicious Plant -> INSTANT AMBUSH & SWALLOW!
                local sw = BARNACLE_GIANT.BeginGrab(ply, self)
                if sw then
                    local stomach = self:CreateStomachChamber()
                    self:SetAmbushEnd(now + 1.4)
                    self.CooldownUntil = now + 1.2
                    self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 94, math.random(84, 94), 1.0, CHAN_WEAPON)
                    self:EmitSound("npc/barnacle/barnacle_gulp1.wav", 96, math.random(82, 92), 1.0, CHAN_VOICE)
                    if TBMG_SendNotice then
                        TBMG_SendNotice(ply, "[Suspicious Bush] IT WAS A TRAP!! The bush snapped shut and swallowed you whole!", "255,115,95", 3.0)
                    end
                    BARNACLE_GIANT.EmitCaption(self, "[Ambush bush gulp]", 2.6, 1200, "255,115,95", "susp_eat", 0.5)
                    BARNACLE_GIANT.EnterEatenState(ply, self, stomach, self:GetCapacityCounts())
                    break
                end
            end
        end
    end

    self:NextThink(now + 0.08)
    return true
end
