AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

local LL_IDLE    = 0
local LL_CHASE   = 1
local LL_TRAPPED = 2
local LL_SPIT    = 3
local LL_DEAD    = 4
local LL_VACUUM  = 5 -- Distance-ramping suction pull (weak far -> VERY strong close!)

local VACUUM_MAX_RANGE = 460
local VACUUM_MIN_RANGE = 88
local VACUUM_DURATION  = 2.6

local ActiveLikeLikes = {} -- [ent] = true
local TrappedPlayers  = {} -- [ply] = { ll = ent, struggles = 0, lastStruggle = 0, savedWeps = ..., savedAmmo = ... }

local function SaveAndLockForLikeLike(ply, data)
    data.savedWeps   = {}
    data.savedAmmo   = {}
    data.savedActive = IsValid(ply:GetActiveWeapon()) and ply:GetActiveWeapon():GetClass() or ""

    for _, wep in ipairs(ply:GetWeapons()) do
        if IsValid(wep) then
            data.savedWeps[#data.savedWeps + 1] = { class = wep:GetClass(), clip1 = wep:Clip1(), clip2 = wep:Clip2() }
        end
    end
    for ammoId, cnt in pairs(ply:GetAmmo() or {}) do
        if cnt > 0 then data.savedAmmo[ammoId] = cnt end
    end

    ply.ZLL_WeaponsLocked = false
    ply:StripWeapons()
    local fists = ply:Give("weapon_fists")
    if IsValid(fists) then ply:SelectWeapon("weapon_fists") end
    ply.ZLL_WeaponsLocked = true
end

local function RestoreFromLikeLike(ply, data)
    if not IsValid(ply) or not data then return end
    ply.ZLL_WeaponsLocked = false
    if not ply:Alive() then return end

    ply:StripWeapons()
    ply:RemoveAllAmmo()
    for _, wInfo in ipairs(data.savedWeps or {}) do
        local g = ply:Give(wInfo.class, true)
        if IsValid(g) then
            if wInfo.clip1 and wInfo.clip1 >= 0 then g:SetClip1(wInfo.clip1) end
            if wInfo.clip2 and wInfo.clip2 >= 0 then g:SetClip2(wInfo.clip2) end
        end
    end
    for ammoId, cnt in pairs(data.savedAmmo or {}) do
        ply:SetAmmo(cnt, ammoId)
    end
    if data.savedActive and data.savedActive ~= "" and ply:HasWeapon(data.savedActive) then
        ply:SelectWeapon(data.savedActive)
    end
end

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
                self.Bullseye:SetPos(tr.HitPos + Vector(0, 0, 30))
            end
            return
        end
    end
end

function ENT:Initialize()
    self.IsZeldaLikeLike = true
    self.IsDead          = false
    self.Victim          = nil
    self.VictimIsNPC     = false
    self.NextChew        = 0
    self.NextSlitherSnd  = 0
    self.NextRelRefresh  = 0
    self.NextVacuumTime  = CurTime() + math.Rand(3.5, 6.0)
    self.VacuumEndTime   = 0
    self.CooldownUntil   = 0
    self.Bullseye        = nil

    -- Full-height 0..58u & full-width +-29u hitbox using verified stock PHX tube1x1x1.mdl scaled 1.22x!
    -- (Studio hitbox natively spans min=(-28.9,-28.9,0) to max=(28.9,28.9,58.0) -> bullets hit top, middle & bottom!)
    local mins, maxs = Vector(-29, -29, 0), Vector(29, 29, 59)
    self:SetModel("models/hunter/tubes/tube1x1x1.mdl")
    self:SetModelScale(1.22, 0)
    self:Activate()
    self:PhysicsInitBox(mins, maxs)
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(mins, maxs)
    self:SetCollisionGroup(COLLISION_GROUP_NPC)
    self:DrawShadow(true)
    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:EnableMotion(false)
        phys:Sleep()
    end

    self:SetMaxHealth(280)
    self:SetHealth(280)

    self:SetLLState(LL_IDLE)
    self:SetStateStart(CurTime())
    self:SetAimYaw(self:GetAngles().y)
    self:SetChewPulseEnd(0)
    self:SetFlinchEnd(0)
    self:SetIsVacuuming(false)
    self:SetTrappedVictim(NULL)
    self:SetVacuumTarget(NULL)

    ActiveLikeLikes[self] = true
    ZLL_ActiveEntities[self] = true
    -- Defer Bullseye spawn past Sandbox's TryFixPropPosition() so its upward OBB trace NEVER shoves us underground!
    self:SnapToFloor()
    timer.Simple(0, function()
        if IsValid(self) and not self.IsDead then
            self:SnapToFloor()
        end
    end)
    timer.Simple(0.05, function()
        if IsValid(self) and not self.IsDead then
            self:CreateTargetBullseye()
        end
    end)
end

function ENT:CreateTargetBullseye()
    if IsValid(self.Bullseye) then return end
    local bull = ents.Create("npc_bullseye")
    if not IsValid(bull) then return end
    bull:SetPos(self:GetPos() + Vector(0, 0, 32))
    bull:SetKeyValue("spawnflags", "65536")
    bull:SetKeyValue("health", "99999")
    bull:Spawn()
    bull:Activate()
    bull:SetSolid(SOLID_BBOX)
    bull:SetCollisionBounds(Vector(-26, -26, -24), Vector(26, 26, 28))
    bull:SetCollisionGroup(COLLISION_GROUP_WEAPON)
    bull:SetNoDraw(true)
    bull:SetHealth(99999)
    bull:SetMaxHealth(99999)
    bull.BG_BullseyeOwner = self
    bull.DoNotDuplicate   = true
    self.Bullseye = bull
end

function ENT:RefreshNPCHostility()
    if self.IsDead or not IsValid(self.Bullseye) then return end
    local bull = self.Bullseye
    local pos  = self:GetPos()
    bull:SetPos(pos + Vector(0, 0, 30))

    for _, npc in ipairs(ents.FindInSphere(pos, 1100)) do
        if IsValid(npc) and npc:IsNPC() and npc ~= bull and npc ~= self.Victim and npc:Health() > 0 then
            if not npc.BG_BullseyeOwner then
                local cls = npc:GetClass()
                if cls ~= "npc_barnacle" and cls ~= "npc_bullseye" then
                    npc:AddEntityRelationship(bull, D_HT, 90)
                end
            end
        end
    end
end

function ENT:CanGrabEnt(ent)
    if not IsValid(ent) then return false end
    if CurTime() < (ent.ZLL_ImmuneUntil or 0) then return false end
    if ent:IsPlayer() then
        if not ent:Alive() or ent:InVehicle() or ent:GetMoveType() == MOVETYPE_NOCLIP then return false end
        if TrappedPlayers[ent] or ent:GetNWBool("BG_Swallowed", false) then return false end
        if ent:GetNWBool("MCPD_InPrison", false) then return false end
        return true
    elseif TBMG_IsNPC(ent) then
        local cv = GetConVar("barnacle_eat_npcs")
        if cv and not cv:GetBool() then return false end
        if ent:Health() <= 0 or ent.BG_BullseyeOwner or ent.ZLL_Trapped then return false end
        local cls = ent:GetClass()
        if cls == "npc_bullseye" or cls == "npc_barnacle" or cls == "npc_combinegunship" or cls == "npc_helicopter" or cls == "npc_strider" or cls == "npc_manhack" then
            return false
        end
        return true
    end
    return false
end

function ENT:GrabVictim(ent)
    if not IsValid(ent) or IsValid(self.Victim) then return end

    self.Victim      = ent
    self.VictimIsNPC = TBMG_IsNPC(ent)
    self.NextChew    = CurTime() + 1.2
    self:SetIsVacuuming(false)
    self:SetVacuumTarget(NULL)
    self:SetTrappedVictim(ent)
    self:SetLLState(LL_TRAPPED)
    self:SetStateStart(CurTime())
    self:SetChewPulseEnd(CurTime() + 0.55)

    self:EmitSound("npc/barnacle/barnacle_gulp1.wav", 92, 108, 1.0, CHAN_VOICE)
    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(self, "[Like Like swallow sound]", 2.6, 1100, "255,115,105", "ll_swallow", 0.5)
    end

    if ent:IsPlayer() then
        local data = {
            ll           = self,
            struggles    = 0,
            lastStruggle = 0,
            needed       = 10,
        }
        TrappedPlayers[ent] = data
        SaveAndLockForLikeLike(ent, data)

        ent:SetNWEntity("ZLL_TrappedBy", self)
        ent:SetMoveType(MOVETYPE_NONE)
        ent:SetVelocity(Vector(0, 0, 0))
        -- Place feet near base so torso sits inside the 3 red rings & HEAD sticks cleanly out the pale top lip!
        ent:SetPos(self:GetPos() + Vector(0, 0, 2))
        if TBMG_SendGuide then TBMG_SendGuide(ent, "[Like Like] Mash [MOUSE1] or [SPACE] to pop out!") end
    else
        ent.ZLL_Trapped = true
        ent:SetNWEntity("ZLL_TrappedBy", self)
        ent:StopMoving()
        ent:ClearSchedule()
        ent:SetMoveType(MOVETYPE_NONE)
        ent:SetPos(self:GetPos() + Vector(0, 0, 2))
    end
end

function ENT:ReleaseVictim(poppedFree)
    local v = self.Victim
    self.Victim      = nil
    self.VictimIsNPC = false
    self:SetTrappedVictim(NULL)

    if IsValid(v) then
        v.ZLL_ImmuneUntil = CurTime() + 3.8
        v:SetNWEntity("ZLL_TrappedBy", NULL)

        local yawRad = math.rad(self:GetAimYaw())
        local fwd = Vector(math.cos(yawRad), math.sin(yawRad), 0)
        local popPos = self:GetPos() + fwd * 58 + Vector(0, 0, 48)
        local tr = util.TraceHull({
            start  = self:GetPos() + Vector(0, 0, 56),
            endpos = popPos,
            mins   = Vector(-16, -16, 0),
            maxs   = Vector(16, 16, 72),
            filter = { self, self.Bullseye, v },
            mask   = MASK_PLAYERSOLID,
        })
        if tr.Hit then popPos = self:GetPos() + Vector(0, 0, 66) end

        if v:IsPlayer() then
            local data = TrappedPlayers[v]
            TrappedPlayers[v] = nil
            RestoreFromLikeLike(v, data)
            if v:Alive() then
                v:SetMoveType(MOVETYPE_WALK)
                v:SetPos(popPos)
                v:SetVelocity(fwd * 195 + Vector(0, 0, 240))
            end
        else
            v.ZLL_Trapped = false
            if v:Health() > 0 then
                v:SetMoveType(MOVETYPE_STEP)
                v:SetPos(popPos)
                v:SetVelocity(fwd * 150 + Vector(0, 0, 180))
            end
        end
    end

    if not self.IsDead then
        self.CooldownUntil = CurTime() + 3.2
        self:SetLLState(LL_SPIT)
        self:SetStateStart(CurTime())
        self:EmitSound("npc/barnacle/barnacle_bark1.wav", 88, 115, 0.9, CHAN_VOICE)
        if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
            BARNACLE_GIANT.EmitCaption(self, "[Like Like spits victim out]", 2.5, 1050, "245,190,150", "ll_spit", 0.8)
        end
        timer.Simple(0.85, function()
            if IsValid(self) and not self.IsDead and self:GetLLState() == LL_SPIT then
                self:SetLLState(LL_IDLE)
                self:SetStateStart(CurTime())
            end
        end)
    end
end

function ENT:RegisterPlayerStruggle(ply)
    local data = TrappedPlayers[ply]
    if not data or data.ll ~= self then return end
    local now = CurTime()
    if now < (data.lastStruggle or 0) + 0.16 then return end
    data.lastStruggle = now
    data.struggles = (data.struggles or 0) + 1

    self:SetFlinchEnd(now + 0.25)
    self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 84, math.random(96, 110), 0.9, CHAN_AUTO)
    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(ply, "[Like Like squishy struggle]", 1.8, 0, "245,190,150", "ll_struggle", 1.8, ply)
    end

    if data.struggles >= (data.needed or 10) then
        if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[Like Like] You wriggled free and popped out the top!") end
        self:ReleaseVictim(true)
    end
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    local atk = dmginfo:GetAttacker()
    -- Victim trapped inside cannot gun-cheese it from inside (they use struggle instead!)
    if IsValid(atk) and atk == self.Victim then return end

    local dmg = dmginfo:GetDamage() or 0
    if dmg <= 0 then return end

    self:SetHealth(self:Health() - dmg)
    self:SetFlinchEnd(CurTime() + 0.22)
    self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 82, math.random(92, 108), 0.85, CHAN_AUTO)
    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(self, "[Like Like fleshy hit]", 1.8, 950, "235,155,140", "ll_hurt", 1.8)
    end

    if self:Health() <= 0 then
        self:DieNow(atk)
    end
end

function ENT:DieNow(killer)
    if self.IsDead then return end
    self.IsDead = true
    self:SetLLState(LL_DEAD)
    self:SetIsVacuuming(false)
    ActiveLikeLikes[self] = nil
    ZLL_ActiveEntities[self] = nil

    if IsValid(self.Victim) then
        self:ReleaseVictim(true)
    end
    if IsValid(self.Bullseye) then
        self.Bullseye:Remove()
        self.Bullseye = nil
    end

    local pos = self:GetPos() + Vector(0, 0, 28)
    self:EmitSound("npc/barnacle/barnacle_die" .. math.random(1, 2) .. ".wav", 95, 104, 1.0, CHAN_VOICE)
    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(self, "[Like Like death groan]", 2.6, 1150, "245,190,150")
    end

    local ed = EffectData()
    ed:SetOrigin(pos)
    util.Effect("BloodImpact", ed, true, true)

    -- Drop a couple of small fleshy gibs & a usable armor battery (classic Like Like loot!)
    local bat = ents.Create("item_battery")
    if IsValid(bat) then
        bat:SetPos(pos + Vector(0, 0, 12))
        bat:Spawn()
        bat:Activate()
    end

    self:Remove()
end

function ENT:OnRemove()
    ActiveLikeLikes[self] = nil
    ZLL_ActiveEntities[self] = nil
    if IsValid(self.Victim) then
        self:ReleaseVictim(false)
    end
    if IsValid(self.Bullseye) then
        self.Bullseye:Remove()
    end
end

function ENT:MoveToward(targetPos, dt)
    local pos  = self:GetPos()
    local diff = targetPos - pos
    diff.z = 0
    local dist = diff:Length()
    if dist < 4 then return end

    local dir = diff / dist
    local desiredYaw = dir:Angle().y
    local curYaw = self:GetAimYaw()
    self:SetAimYaw(math.ApproachAngle(curYaw, desiredYaw, 180 * dt))

    local step = math.min(dist, 92 * dt) -- Classic steady creepy Zelda Like Like slither!
    local nextXY = pos + dir * step

    -- Horizontal wall check
    local wallTr = util.TraceHull({
        start  = pos + Vector(0, 0, 18),
        endpos = nextXY + Vector(0, 0, 18),
        mins   = Vector(-24, -24, 0),
        maxs   = Vector(24, 24, 38),
        filter = { self, self.Bullseye },
        mask   = MASK_NPCSOLID_BRUSHONLY,
    })
    if wallTr.Hit then return end

    -- Ground stick check (prevents walking off cliffs / floating)
    local groundTr = util.TraceHull({
        start  = nextXY + Vector(0, 0, 28),
        endpos = nextXY - Vector(0, 0, 52),
        mins   = Vector(-22, -22, 0),
        maxs   = Vector(22, 22, 8),
        filter = { self, self.Bullseye },
        mask   = MASK_NPCSOLID_BRUSHONLY,
    })
    if groundTr.Hit and not groundTr.StartSolid then
        self:SetPos(groundTr.HitPos)
    end
end

function ENT:Think()

    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then
        self:NextThink(CurTime() + 0.25)
        return true
    end
    if self.IsDead then return end
    local now = CurTime()
    local dt  = 0.05

    if now >= (self.NextRelRefresh or 0) then
        self.NextRelRefresh = now + 1.5
        self:RefreshNPCHostility()
    end

    -- 1. Currently holding a victim inside (HEAD STICKING OUT THE TOP!)
    if IsValid(self.Victim) then
        local v = self.Victim
        local alive = (v:IsPlayer() and v:Alive()) or (TBMG_IsNPC(v) and v:Health() > 0)
        if not alive then
            self:ReleaseVictim(false)
            self:NextThink(now + dt)
            return true
        end

        -- Keep torso firmly inside the 3 red rings with head poking cleanly out the pale top lip!
        v:SetPos(self:GetPos() + Vector(0, 0, 2))
        v:SetVelocity(Vector(0, 0, 0))

        if now >= (self.NextChew or 0) then
            self.NextChew = now + 1.35
            self:SetChewPulseEnd(now + 0.55)
            self:EmitSound("npc/barnacle/barnacle_crunch" .. math.random(2, 3) .. ".wav", 86, 110, 0.9, CHAN_AUTO)
            if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
                BARNACLE_GIANT.EmitCaption(self, "[Like Like chewing sound]", 2.2, 1000, "255,115,105", "ll_chew", 1.8)
            end

            if v:IsPlayer() then
                -- Classic Zelda Like Like touch: nibbles 5 Suit Armor + 6 HP per squeeze!
                if v:Armor() > 0 then
                    v:SetArmor(math.max(0, v:Armor() - 5))
                end
                local dmg = DamageInfo()
                dmg:SetDamage(6)
                dmg:SetAttacker(self)
                dmg:SetInflictor(v:Health() > 6 and self or TBMG_DigestMark(self))    -- the last squeeze: digested
                dmg:SetDamageType(DMG_CRUSH)
                v:TakeDamageInfo(dmg)
                util.ScreenShake(v:GetPos(), 4.0, 6.0, 0.45, 160)
            else
                local dmg = DamageInfo()
                dmg:SetDamage(24)
                dmg:SetAttacker(self)
                dmg:SetInflictor(v:Health() > 24 and self or TBMG_DigestMark(self))
                dmg:SetDamageType(DMG_CRUSH)
                v:TakeDamageInfo(dmg)
            end
        end

        self:NextThink(now + dt)
        return true
    end

    -- 2. Hunting nearest eligible Player or NPC
    if now >= (self.CooldownUntil or 0) and self:GetLLState() ~= LL_SPIT then
        local pos = self:GetPos()
        local bestTarget, bestD2 = nil, 760 * 760

        for _, ent in ipairs(ents.FindInSphere(pos, 760)) do
            if ent ~= self and self:CanGrabEnt(ent) then
                local d2 = ent:GetPos():DistToSqr(pos)
                if d2 < bestD2 then
                    local tr = util.TraceLine({
                        start  = pos + Vector(0, 0, 36),
                        endpos = ent:WorldSpaceCenter(),
                        filter = { self, self.Bullseye, ent },
                        mask   = MASK_SOLID_BRUSHONLY,
                    })
                    if not tr.Hit then
                        bestD2 = d2
                        bestTarget = ent
                    end
                end
            end
        end

        if IsValid(bestTarget) then
            local dist = math.sqrt(bestD2)
            local canEatTarget = (not bestTarget:IsPlayer()) or (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerEatingEnabled())
            if dist <= 74 then
                if canEatTarget then
                    self:GrabVictim(bestTarget)
                else
                    -- Global Eating OFF: Ground Like Like never tries to eat the player—deals direct bite damage!
                    if bestTarget:Armor() > 0 then
                        bestTarget:SetArmor(math.max(0, bestTarget:Armor() - 5))
                    end
                    local dmg = DamageInfo()
                    dmg:SetDamage(35)
                    dmg:SetDamageType(DMG_CRUSH)
                    dmg:SetAttacker(self)
                    dmg:SetInflictor(self)
                    dmg:SetDamagePosition(bestTarget:WorldSpaceCenter())
                    bestTarget:TakeDamageInfo(dmg)

                    local push = bestTarget:GetPos() - pos
                    push.z = 0
                    if push:LengthSqr() > 1 then push:Normalize() else push = Vector(1, 0, 0) end
                    bestTarget:SetVelocity(push * 220 + Vector(0, 0, 120))
                    bestTarget:ViewPunch(Angle(-9, math.Rand(-7, 7), 0))
                    self:SetChewPulseEnd(now + 0.45)
                    self:EmitSound("npc/barnacle/barnacle_crunch" .. math.random(2, 3) .. ".wav", 90, 102, 1.0, CHAN_WEAPON)
                    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
                        BARNACLE_GIANT.EmitCaption(self, "[Like Like bite sound]", 2.0, 1050, "255,115,105", "ll_bite", 0.5)
                    end
                    self.CooldownUntil = now + 1.35
                end
            else
                -- Periodically activate Distance-Ramping Vacuum Suction ONLY when eating is allowed for this target!
                if canEatTarget and self:GetIsVacuuming() then
                    local stillInRange = (dist <= VACUUM_MAX_RANGE + 40)
                    if now >= (self.VacuumEndTime or 0) or not stillInRange then
                        self:SetIsVacuuming(false)
                        self:SetVacuumTarget(NULL)
                        self.NextVacuumTime = now + math.Rand(4.5, 7.5)
                        self:SetLLState(LL_CHASE)
                        self:SetStateStart(now)
                    else
                        local desiredYaw = (bestTarget:GetPos() - pos):Angle().y
                        self:SetAimYaw(math.ApproachAngle(self:GetAimYaw(), desiredYaw, 220 * dt))
                        self:SetVacuumTarget(bestTarget)
                        -- Apply direct suction drag to NPCs (players are smoothly pulled in SetupMove below!)
                        if TBMG_IsNPC(bestTarget) then
                            local toMe = (pos + Vector(0, 0, 24) - bestTarget:GetPos())
                            local d = math.max(1, toMe:Length())
                            local closeness = 1.0 - math.Clamp((d - 75) / (VACUUM_MAX_RANGE - 75), 0, 1)
                            local pullSpd = Lerp(closeness * closeness, 95, 360)
                            bestTarget:SetVelocity((toMe / d) * pullSpd * dt * 12)
                            -- Angel is moved by script and ignores velocity, so drag him
                            if bestTarget.IsAngelWolf then
                                bestTarget:SetPos(bestTarget:GetPos() + Vector(toMe.x, toMe.y, 0) * (pullSpd * dt / d))
                            end
                        end
                    end
                elseif canEatTarget and dist >= VACUUM_MIN_RANGE and dist <= VACUUM_MAX_RANGE and now >= (self.NextVacuumTime or 0) then
                    self:SetIsVacuuming(true)
                    self:SetVacuumTarget(bestTarget)
                    self.VacuumEndTime = now + VACUUM_DURATION
                    self:SetLLState(LL_VACUUM)
                    self:SetStateStart(now)
                    self:EmitSound("npc/barnacle/barnacle_tongue_pull1.wav", 88, 74, 0.9, CHAN_VOICE)
                    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
                        BARNACLE_GIANT.EmitCaption(self, "[Like Like vacuum suction sound]", 2.8, 1150, "255,140,110", "ll_vacuum", 2.0)
                    end
                else
                    if self:GetIsVacuuming() then
                        self:SetIsVacuuming(false)
                        self:SetVacuumTarget(NULL)
                    end
                    if self:GetLLState() ~= LL_CHASE then
                        self:SetLLState(LL_CHASE)
                        self:SetStateStart(now)
                    end
                    self:MoveToward(bestTarget:GetPos(), dt)
                    if now >= (self.NextSlitherSnd or 0) then
                        self.NextSlitherSnd = now + 1.4
                        self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 68, 82, 0.45, CHAN_BODY)
                        if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
                            BARNACLE_GIANT.EmitCaption(self, "[Like Like fleshy slithering]", 2.0, 750, "235,155,140", "ll_slither", 3.6)
                        end
                    end
                end
            end
        else
            if self:GetIsVacuuming() then
                self:SetIsVacuuming(false)
                self:SetVacuumTarget(NULL)
            end
            if self:GetLLState() ~= LL_IDLE then
                self:SetLLState(LL_IDLE)
                self:SetStateStart(now)
            end
        end
    end

    self:NextThink(now + dt)
    return true
end

-- ============================================================================
-- GLOBAL STRUGGLE & SAFETY HOOKS FOR FLOOR LIKE LIKE
-- ============================================================================

hook.Add("KeyPress", "ZeldaLikeLike_StruggleInput", function(ply, key)
    if not IsValid(ply) or not TrappedPlayers[ply] then return end
    if key == IN_ATTACK or key == IN_JUMP then
        local ll = TrappedPlayers[ply].ll
        if IsValid(ll) and ll.RegisterPlayerStruggle then
            ll:RegisterPlayerStruggle(ply)
        end
    end
end)

hook.Add("PlayerDeath", "ZeldaLikeLike_ReleaseOnDeath", function(ply)
    local data = TrappedPlayers[ply]
    if data and IsValid(data.ll) then
        data.ll:ReleaseVictim(false)
    end
end)

hook.Add("PlayerDisconnected", "ZeldaLikeLike_ReleaseOnDisconnect", function(ply)
    local data = TrappedPlayers[ply]
    if data and IsValid(data.ll) then
        data.ll:ReleaseVictim(false)
    end
end)

hook.Add("PlayerNoClip", "ZeldaLikeLike_NoNoclipWhileTrapped", function(ply, desired)
    if desired and TrappedPlayers[ply] then return false end
end)

hook.Add("PlayerSwitchWeapon", "ZeldaLikeLike_LockWeapons", function(ply, _, newWep)
    if IsValid(ply) and ply.ZLL_WeaponsLocked then
        if not IsValid(newWep) or newWep:GetClass() ~= "weapon_fists" then return true end
    end
end)
