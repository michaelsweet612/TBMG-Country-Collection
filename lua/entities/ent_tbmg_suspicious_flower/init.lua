AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- SUSPICIOUS FLOWER (Form-Based Transforming Mimic Plant!)
--   • Disguised Form: Looks like a cute leafy flower. NO npc_bullseye exists,
--     so casual NPCs & MCPD completely ignore it (hostility strictly by FORM!).
--   • Transformed Form (when prey comes within 245u): Grows rapidly into a
--     large hostile leafy Plant Monster! Spawns an unoccluded npc_bullseye so
--     ALL nearby NPCs IMMEDIATELY recognize it & start shooting at it!
--   • Reverts cleanly back to cute flower when prey leaves (> 480u for 2.8s),
--     removing its npc_bullseye so NPCs stop shooting and ignore it again!
-- ============================================================================

local FSTATE_FLOWER   = 0
local FSTATE_IDLE     = 1
local FSTATE_COIL     = 2
local FSTATE_LUNGE    = 3
local FSTATE_RETRACT  = 4
local FSTATE_SPIT     = 5
local FSTATE_DEAD     = 6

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
    local me, bull = self, self.Bullseye
    local function floorFilter(e)
        return e ~= me and e ~= bull and not e:IsPlayer() and not TBMG_IsNPC(e)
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
            if IsValid(self.Bullseye) then
                self.Bullseye:SetPos(tr.HitPos + Vector(0, 0, 112))
            end
            return
        end
    end
end

function ENT:Initialize()
    self.IsSuspiciousFlower = true
    self.IsDead             = false
    self.PrintName          = "Suspicious Flower"
    self.Bullseye           = nil
    self.TransformFrac      = 0
    self.LastPreyNearTime   = 0
    self.LungeTarget        = nil
    self.AcidTarget         = nil
    self.AcidFired          = false
    self.SpawnGraceUntil    = CurTime() + 3.0
    self.NextAttack         = CurTime() + 3.0
    self.NextAcidSpit       = CurTime() + 3.5
    self.NextRelRefresh     = 0

    self:SetModel("models/hunter/misc/sphere075x075.mdl")
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-20, -20, 0), Vector(20, 20, 32))
    self:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE) -- Harmless tiny flower when disguised!
    self:SetMaxHealth(420)
    self:SetHealth(420)

    self:SetIsTransformed(false)
    self:SetPlantState(FSTATE_FLOWER)
    self:SetTransformFrac(0)
    self:SetStateStart(CurTime())
    self:SetAimYaw(self:GetAngles().y)
    self:SetStrikeTargetPos(self:GetPos() + self:GetForward() * 80 + Vector(0, 0, 48))

    self:SnapToFloor()
    timer.Simple(0, function()
        if IsValid(self) and not self.IsDead then
            self:SnapToFloor()
        end
    end)
end

function ENT:SpawnHostileBullseye()
    if IsValid(self.Bullseye) or self.IsDead then return end
    local bull = ents.Create("npc_bullseye")
    if not IsValid(bull) then return end
    bull:SetPos(self:GetPos() + Vector(0, 0, 112))
    bull:SetAngles(self:GetAngles())
    bull:SetKeyValue("spawnflags", "131072")
    bull:SetKeyValue("health", "99999")
    bull:Spawn()
    bull:Activate()
    bull:SetSolid(SOLID_BBOX)
    bull:SetCollisionBounds(Vector(-32, -32, -26), Vector(32, 32, 42))
    bull:SetCollisionGroup(COLLISION_GROUP_WEAPON)
    bull:SetNoDraw(true)
    bull:SetHealth(99999)
    bull:SetMaxHealth(99999)
    bull.BG_BullseyeOwner = self
    bull.DoNotDuplicate   = true
    self.Bullseye = bull
    self:AlertNearbyNPCs()
end

function ENT:RemoveHostileBullseye()
    if not IsValid(self.Bullseye) then return end
    local bull = self.Bullseye
    self.Bullseye = nil
    -- Clear enemy lock on any NPC shooting it since it disguised back into an innocent flower!
    for _, npc in ipairs(ents.FindInSphere(self:GetPos(), 2000)) do
        if IsValid(npc) and npc:IsNPC() and npc:GetEnemy() == bull then
            npc:SetEnemy(NULL)
            npc:ClearEnemyMemory(bull)
            npc:ClearSchedule()
        end
    end
    bull:Remove()
end

function ENT:AlertNearbyNPCs()
    if self.IsDead or not IsValid(self.Bullseye) or not self:GetIsTransformed() then return end
    local bull = self.Bullseye
    local bPos = bull:GetPos()
    for _, npc in ipairs(ents.FindInSphere(self:GetPos(), 1650)) do
        if IsValid(npc) and npc:IsNPC() and npc ~= bull and npc:Health() > 0 and not npc.BG_BullseyeOwner then
            local cls = npc:GetClass()
            if cls ~= "npc_barnacle" and cls ~= "npc_bullseye" then
                npc:AddEntityRelationship(bull, D_HT, 99)
                bull:AddEntityRelationship(npc, D_HT, 99)
                npc:UpdateEnemyMemory(bull, bPos)
                if not IsValid(npc:GetEnemy()) then
                    npc:SetEnemy(bull)
                end
            end
        end
    end
end

function ENT:EnterMonsterForm()
    if self:GetIsTransformed() then return end
    self:SetIsTransformed(true)
    self:SetPlantState(FSTATE_IDLE)
    self:SetStateStart(CurTime())
    self:SetCollisionBounds(Vector(-40, -40, 0), Vector(40, 40, 82))
    self:SetCollisionGroup(COLLISION_GROUP_NONE)
    self:EmitSound("npc/barnacle/barnacle_bark1.wav", 92, 86, 1.0, CHAN_VOICE)
    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(self, "[Plant mutation sound]", 2.6, 1200, "255,135,95", "flower_grow", 1.5)
    end
    self:SpawnHostileBullseye()
end

function ENT:RevertToFlowerForm()
    if not self:GetIsTransformed() then return end
    self:SetIsTransformed(false)
    self:SetPlantState(FSTATE_FLOWER)
    self:SetStateStart(CurTime())
    self:SetCollisionBounds(Vector(-20, -20, 0), Vector(20, 20, 32))
    self:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
    self.LungeTarget = nil
    self.AcidTarget  = nil
    self:RemoveHostileBullseye()
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end
    local atk = dmginfo:GetAttacker()
    local inf = dmginfo:GetInflictor()
    if (IsValid(inf) and inf:GetClass() == "grenade_spit" and inf:GetOwner() == self) or atk == self then
        dmginfo:SetDamage(0)
        return
    end

    -- Getting attacked forces it straight into Monster Form!
    if not self:GetIsTransformed() then
        self.LastPreyNearTime = CurTime()
        self:EnterMonsterForm()
    end

    self:SetHealth(self:Health() - dmg)
    self:SetPunchFlinchEnd(CurTime() + 0.25)

    local ed = EffectData()
    ed:SetOrigin(dmginfo:GetDamagePosition())
    ed:SetColor(1)
    util.Effect("BloodImpact", ed, true, true)

    if self:Health() <= 0 then
        self.IsDead = true
        self:SetPlantState(FSTATE_DEAD)
        self:SetSolid(SOLID_NONE)
        self:RemoveHostileBullseye()
        self:EmitSound("npc/barnacle/barnacle_die2.wav", 92, 92, 1.0, CHAN_VOICE)
        timer.Simple(3.2, function() if IsValid(self) then self:Remove() end end)
    end
end

function ENT:OnRemove()
    self:RemoveHostileBullseye()
end

function ENT:FindNearestPrey(maxRange)
    local pos = self:GetPos()
    local best, bestDist = nil, maxRange + 1
    for _, ent in ipairs(ents.FindInSphere(pos, maxRange)) do
        if IsValid(ent) and ent ~= self and ent ~= self.Bullseye then
            local validPly = ((not (TBMG_IgnorePlayers and TBMG_IgnorePlayers())) and ent:IsPlayer() and ent:Alive()) and not ent:GetNWBool("TBMG_HiddenInBush", false) and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerSwallowed(ent))
            local validNpc = TBMG_IsNPC(ent) and ent:Health() > 0 and not ent.BG_BullseyeOwner and ent:GetClass() ~= "npc_barnacle" and ent:GetClass() ~= "npc_bullseye" and not (BARNACLE_GIANT and BARNACLE_GIANT.IsNPCSwallowed(ent))
            if validPly or validNpc then
                local d = pos:Distance(ent:GetPos())
                if d < bestDist then
                    local tr = util.TraceLine({
                        start  = pos + Vector(0, 0, 46),
                        endpos = ent:WorldSpaceCenter(),
                        filter = { self, self.Bullseye, ent },
                        mask   = MASK_SOLID_BRUSHONLY,
                    })
                    if not tr.Hit then
                        bestDist = d
                        best = ent
                    end
                end
            end
        end
    end
    return best, bestDist
end

function ENT:LaunchFlowerAcid(target)
    if not IsValid(target) then return end
    local yawRad = math.rad(self:GetAimYaw())
    local startPos = self:GetPos() + Vector(math.cos(yawRad) * 42, math.sin(yawRad) * 42, 126)
    local tgtPos = target:WorldSpaceCenter() + target:GetVelocity() * 0.2
    self:EmitSound("npc/antlion/attack_single2.wav", 92, math.random(92, 108), 1.0, CHAN_WEAPON)

    local diff = tgtPos - startPos
    local horiz = Vector(diff.x, diff.y, 0):Length()
    local flightT = math.Clamp(horiz / 720, 0.38, 1.2)
    for i = 1, 2 do
        local spit = ents.Create("grenade_spit")
        if IsValid(spit) then
            local spread = (i == 1) and Vector(0, 0, 0) or Vector(math.Rand(-45, 45), math.Rand(-45, 45), math.Rand(-8, 22))
            local aim = (tgtPos + spread) - startPos
            local vel = Vector(aim.x / flightT, aim.y / flightT, math.Clamp((aim.z + 300 * flightT * flightT) / flightT, 85, 580))
            spit:SetPos(startPos)
            spit:SetOwner(self)
            spit:SetSaveValue("m_flDamage", 14)
            spit:Spawn()
            spit:Activate()
            local phys = spit:GetPhysicsObject()
            if IsValid(phys) then phys:SetVelocity(vel) else spit:SetVelocity(vel) end
        end
    end
end

function ENT:Think()

    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then
        self:NextThink(CurTime() + 0.25)
        return true
    end
    local now = CurTime()
    local dt  = 0.04
    if self.IsDead then
        self:NextThink(now + 0.1)
        return true
    end

    local isMon = self:GetIsTransformed()
    local targetFrac = isMon and 1.0 or 0.0
    self.TransformFrac = math.Approach(self.TransformFrac, targetFrac, dt * (isMon and 1.9 or 1.2))
    self:SetTransformFrac(self.TransformFrac)

    local prey, dist = self:FindNearestPrey(650)
    if IsValid(prey) and dist <= 475 then
        self.LastPreyNearTime = now
    end

    if not isMon then
        -- Cute innocent disguised flower -> wait patiently during 3s spawn grace, then transform when prey approaches!
        if now >= (self.SpawnGraceUntil or 0) and IsValid(prey) and dist <= 245 then
            self.LastPreyNearTime = now
            self:SetAimYaw((prey:GetPos() - self:GetPos()):Angle().y)
            self:EnterMonsterForm()
        end
    else
        -- Revert cleanly back into a normal cute flower once prey moves far away (> 475u for 2.8s)!
        if (now - (self.LastPreyNearTime or 0)) >= 2.8 then
            self:RevertToFlowerForm()
            self:NextThink(now + dt)
            return true
        end

        -- Keep nearby NPCs actively shooting ONLY while in Monster Form!
        if now >= (self.NextRelRefresh or 0) then
            self.NextRelRefresh = now + 1.1
            self:AlertNearbyNPCs()
        end

        local st = self:GetPlantState()
        local elapsed = now - (self:GetStateStart() or now)

        if st == FSTATE_IDLE then
            if IsValid(prey) then
                self:SetAimYaw(math.ApproachAngle(self:GetAimYaw(), (prey:GetPos() - self:GetPos()):Angle().y, 9.0))
                if dist <= 235 and now >= (self.NextAttack or 0) and self.TransformFrac >= 0.85 then
                    self.LungeTarget = prey
                    self:SetStrikeTargetPos(prey:WorldSpaceCenter())
                    self:SetPlantState(FSTATE_COIL)
                    self:SetStateStart(now)
                    self:EmitSound("npc/barnacle/barnacle_bark2.wav", 88, 92, 1.0, CHAN_VOICE)
                elseif dist >= 245 and dist <= 640 and now >= (self.NextAcidSpit or 0) and self.TransformFrac >= 0.85 then
                    self.AcidTarget   = prey
                    self.AcidFired    = false
                    self.NextAcidSpit = now + math.Rand(2.8, 4.2)
                    self:SetStrikeTargetPos(prey:WorldSpaceCenter())
                    self:SetPlantState(FSTATE_SPIT)
                    self:SetStateStart(now)
                end
            end

        elseif st == FSTATE_COIL then
            if elapsed <= 0.14 and IsValid(self.LungeTarget) then
                self:SetStrikeTargetPos(self.LungeTarget:WorldSpaceCenter())
            end
            if elapsed >= 0.36 then
                self:SetPlantState(FSTATE_LUNGE)
                self:SetStateStart(now)
                self:EmitSound("npc/barnacle/barnacle_tongue_pull1.wav", 90, 95, 1.0, CHAN_AUTO)
            end

        elseif st == FSTATE_LUNGE then
            if elapsed >= 0.24 then
                local strikePos = self:GetStrikeTargetPos()
                for _, ent in ipairs(ents.FindInSphere(strikePos, 78)) do
                    if IsValid(ent) and ent ~= self and ent ~= self.Bullseye and ((((not (TBMG_IgnorePlayers and TBMG_IgnorePlayers())) and ent:IsPlayer() and ent:Alive())) or (TBMG_IsNPC(ent) and ent:Health() > 0)) then
                        local dmg = DamageInfo()
                        dmg:SetDamage(26)
                        dmg:SetDamageType(DMG_SLASH)
                        dmg:SetAttacker(self)
                        dmg:SetInflictor(self)
                        ent:TakeDamageInfo(dmg)
                        self:EmitSound("npc/barnacle/barnacle_crunch3.wav", 92, 95, 1.0, CHAN_WEAPON)
                        break
                    end
                end
                self.NextAttack = now + 1.35
                self:SetPlantState(FSTATE_RETRACT)
                self:SetStateStart(now)
            end

        elseif st == FSTATE_RETRACT then
            if elapsed >= 0.42 then
                self:SetPlantState(FSTATE_IDLE)
                self:SetStateStart(now)
            end

        elseif st == FSTATE_SPIT then
            if not self.AcidFired and elapsed >= 0.30 then
                self.AcidFired = true
                if IsValid(self.AcidTarget) then self:LaunchFlowerAcid(self.AcidTarget) end
            end
            if elapsed >= 0.68 then
                self:SetPlantState(FSTATE_IDLE)
                self:SetStateStart(now)
            end
        end
    end

    self:NextThink(now + dt)
    return true
end
