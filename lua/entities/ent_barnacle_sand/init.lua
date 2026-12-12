AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

local STATE_BURROWED   = 0
local STATE_STALKING   = 1
local STATE_TELEGRAPH  = 2
local STATE_LUNGING    = 3
local STATE_DIGESTING  = 4
local STATE_RETRACTING = 5

local SAND_STALK_RANGE  = 1550
local SAND_STALK_SPEED  = 285
local SAND_ROAM_SPEED   = 125
local SAND_AMBUSH_DIST  = 92
local SAND_GRAB_RADIUS  = 68 -- Tight jaw radius at locked dust-telegraph spot (100% dodgeable!)
local SAND_HEALTH       = 500

--- Antlion-style Sand Surface Detection:
--- Returns true ONLY when the target/point is over sand (`MAT_SAND` or sand/beach/dune texture)!
local function IsPosOnSand(pos, checkDepth)
    local tr = util.TraceLine({
        start  = pos + Vector(0, 0, 28),
        endpos = pos - Vector(0, 0, checkDepth or 130),
        mask   = MASK_SOLID_BRUSHONLY,
    })
    if not tr.Hit then return false, tr end
    if tr.MatType == MAT_SAND then return true, tr end
    local tex = string.lower(tr.HitTexture or "")
    if string.find(tex, "sand", 1, true)
        or string.find(tex, "beach", 1, true)
        or string.find(tex, "dune", 1, true)
    then
        return true, tr
    end
    return false, tr
end

local function IsEntityOnSand(ent)
    if not IsValid(ent) then return false end
    return IsPosOnSand(ent:GetPos(), 155)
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
            return
        end
    end
end

function ENT:Initialize()
    self.IsGiantBarnacle = true
    self.IsSandBarnacle  = true
    self.IsDead          = false
    self.MaxHP           = SAND_HEALTH
    self.StateEnd        = 0
    self.StateStart      = CurTime()
    self.NextDustSnd     = 0
    self.NextTargetScan  = 0
    self.RoamTargetPos   = nil
    self.NextRoamPick    = CurTime() + math.Rand(1.5, 3.5)
    self.NextRelocate    = CurTime() + math.Rand(11.0, 19.0)
    self.StalkTarget     = NULL
    self.SwallowedLarge  = {}
    self.SwallowedCrabs  = {}
    self.Stomach         = NULL
    self.Bullseye        = NULL

    self:SetModel("models/hunter/misc/sphere075x075.mdl")
    self:DrawShadow(false) -- ZERO visible shadow / missing texture orb while hidden under the sand!
    self:PhysicsInit(SOLID_BBOX)
    self:SetCollisionBounds(Vector(-44, -44, 0), Vector(44, 44, 96))
    self:SetMoveType(MOVETYPE_NONE)
    self:SetSolid(SOLID_NONE)
    self:SetHealth(self.MaxHP)
    self:SetMaxHealth(self.MaxHP)

    self:SetSandState(STATE_BURROWED)
    self:SetEmergeFrac(0)
    self:SetMouthOpen(0)
    self:SetIsChewing(false)

    local cvNPCs = GetConVar("barnacle_eat_npcs")
    self:SetNWBool("BG_OptEatNPCs", (not cvNPCs) or cvNPCs:GetBool())

    -- Drop cleanly onto ground & defer bullseye past TryFixPropPosition()
    self:SnapToFloor()
    timer.Simple(0, function()
        if IsValid(self) and not self.IsDead then
            self:SnapToFloor()
        end
    end)

    -- Dedicated Skybox-Safe Curvy Tight-Tube Slimy Tan Sand Stomach!
    local stomach = ents.Create("ent_barnacle_sand_stomach")
    if IsValid(stomach) then
        local safePos = stomach:FindSafeChamberPos(self:GetPos())
        stomach:SetPos(safePos)
        stomach:SetAngles(Angle(0, 0, 0))
        stomach:Spawn()
        stomach:Activate()
        stomach.BarnacleOwner = self
        self.Stomach = stomach
    end

    -- Hidden npc_bullseye so other NPCs can shoot & kill it while emerged!
    timer.Simple(0.05, function()
        if not IsValid(self) or self.IsDead then return end
        local bull = ents.Create("npc_bullseye")
        if IsValid(bull) then
            bull:SetPos(self:GetPos() + Vector(0, 0, -120))
            bull:SetHealth(99999)
            bull:SetMaxHealth(99999)
            bull:SetKeyValue("spawnflags", tostring(bit.bor(65536, 131072)))
            bull:Spawn()
            bull:Activate()
            bull:SetNoDraw(true)
            bull:SetNotSolid(true)
            bull.BG_BullseyeOwner = self
            bull.DoNotDuplicate   = true
            self.Bullseye = bull
        end
    end)
end

function ENT:CountLargeVictims()
    local c = 0
    for ent, _ in pairs(self.SwallowedLarge) do
        if IsValid(ent) then c = c + 1 else self.SwallowedLarge[ent] = nil end
    end
    return c
end

function ENT:CountHeadcrabVictims()
    local c = 0
    for ent, _ in pairs(self.SwallowedCrabs) do
        if IsValid(ent) then c = c + 1 else self.SwallowedCrabs[ent] = nil end
    end
    return c
end

function ENT:HasCapacityFor(ent)
    if not IsValid(ent) or self.IsDead then return false end
    if TBMG_IsNPC(ent) and BARNACLE_GIANT and BARNACLE_GIANT.IsHeadcrabClass(ent:GetClass()) then
        return self:CountHeadcrabVictims() < 15
    end
    return self:CountLargeVictims() < 2
end

function ENT:RegisterSwallowedVictim(ent)
    if not IsValid(ent) then return end
    if TBMG_IsNPC(ent) and BARNACLE_GIANT and BARNACLE_GIANT.IsHeadcrabClass(ent:GetClass()) then
        self.SwallowedCrabs[ent] = true
    else
        self.SwallowedLarge[ent] = true
    end
end

function ENT:UnregisterSwallowedVictim(ent)
    self.SwallowedLarge[ent] = nil
    self.SwallowedCrabs[ent] = nil
end

function ENT:GetSpitOutTransform()
    local ang = Angle(0, math.random(0, 360), 0)
    local dir = ang:Forward()
    local exitPos = self:GetPos() + dir * 96 + Vector(0, 0, 42)
    return exitPos, dir * 240 + Vector(0, 0, 260)
end

function ENT:OnChewStart()
    self:SetIsChewing(true)
end

function ENT:OnChewStop()
    self:SetIsChewing(false)
end

function ENT:OnVictimEscaped(ply)
    self:EmitSound("npc/barnacle/barnacle_bark1.wav", 92, 92, 1.0, CHAN_VOICE)
    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(self, "[Sand Barnacle coughs victim out]", 2.5, 1150, "255,145,80", "sand_escape", 0.8)
    end
    self:SetSandState(STATE_RETRACTING)
    self.StateStart = CurTime()
    self.StateEnd   = CurTime() + 0.65
end

function ENT:OnVictimFullyDigested(wasLarge)
    if wasLarge then
        self:EmitSound("npc/barnacle/barnacle_gulp2.wav", 90, 82, 1.0, CHAN_VOICE)
        if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
            BARNACLE_GIANT.EmitCaption(self, "[Sand Barnacle satisfied gulp]", 2.6, 1100, "240,210,140", "sand_digested", 1.5)
        end
    end
end

function ENT:ForceSpitOutAll()
    for ent, _ in pairs(table.Copy(self.SwallowedLarge)) do
        if IsValid(ent) and BARNACLE_GIANT and BARNACLE_GIANT.ReleaseAnyVictim then
            BARNACLE_GIANT.ReleaseAnyVictim(ent, false, false)
        end
    end
    for ent, _ in pairs(table.Copy(self.SwallowedCrabs)) do
        if IsValid(ent) and BARNACLE_GIANT and BARNACLE_GIANT.ReleaseAnyVictim then
            BARNACLE_GIANT.ReleaseAnyVictim(ent, false, false)
        end
    end
end

function ENT:UpdateOutsideTargetability(emerged)
    if emerged then
        self:SetSolid(SOLID_BBOX)
    else
        self:SetSolid(SOLID_NONE)
    end
    if IsValid(self.Bullseye) then
        self.Bullseye:SetPos(self:GetPos() + Vector(0, 0, emerged and 48 or -120))
        self.Bullseye:SetNotSolid(not emerged)
        if emerged then
            for _, npc in ipairs(ents.FindInSphere(self:GetPos(), 1100)) do
                if IsValid(npc) and npc:IsNPC() and npc ~= self.Bullseye and not npc.BG_BullseyeOwner then
                    if not (BARNACLE_GIANT and BARNACLE_GIANT.IsNPCSwallowed(npc)) then
                        npc:AddEntityRelationship(self.Bullseye, D_HT, 80)
                    end
                end
            end
        end
    end
end

function ENT:EmitSandDustBurst(scale)
    local ed = EffectData()
    ed:SetOrigin(self:GetPos() + Vector(0, 0, 6))
    ed:SetScale(scale or 95)
    util.Effect("ThumperDust", ed, true, true)
end

--- Finds a random verified sand coordinate within [minR, maxR] for idle roaming or underground pop-up relocation!
function ENT:FindRandomSandSpot(minR, maxR)
    local base = self:GetPos()
    for _ = 1, 14 do
        local ang  = math.Rand(0, math.pi * 2)
        local dist = math.Rand(minR, maxR)
        local probe = base + Vector(math.cos(ang) * dist, math.sin(ang) * dist, 96)
        if util.IsInWorld(probe) then
            local onSand, tr = IsPosOnSand(probe, 280)
            if onSand and tr.Hit then
                return tr.HitPos
            end
        end
    end
    return nil
end

function ENT:FindSandTarget()
    if not BARNACLE_GIANT then return NULL end
    local myPos = self:GetPos()
    local bestPly, bestPlyD2 = NULL, SAND_STALK_RANGE * SAND_STALK_RANGE
    local bestNPC, bestNPCD2 = NULL, SAND_STALK_RANGE * SAND_STALK_RANGE

    for _, ply in ipairs(player.GetAll()) do
        if BARNACLE_GIANT.CanGrabPlayer(ply, self) and IsEntityOnSand(ply) then
            local d2 = ply:GetPos():DistToSqr(myPos)
            if d2 < bestPlyD2 then
                bestPlyD2 = d2
                bestPly   = ply
            end
        end
    end
    if IsValid(bestPly) then return bestPly end

    for _, ent in ipairs(ents.FindInSphere(myPos, SAND_STALK_RANGE)) do
        if TBMG_IsNPC(ent) and BARNACLE_GIANT.CanGrabNPC(ent, self) and IsEntityOnSand(ent) then
            local d2 = ent:GetPos():DistToSqr(myPos)
            if d2 < bestNPCD2 then
                bestNPCD2 = d2
                bestNPC   = ent
            end
        end
    end
    return bestNPC
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end
    self:SetHealth(self:Health() - dmg)
    self:EmitSound("npc/barnacle/barnacle_bark2.wav", 86, math.random(85, 102), 0.9, CHAN_VOICE)
    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(self, "[Sand Barnacle hurt shriek]", 2.0, 1050, "240,210,140", "sand_hurt", 2.0)
    end

    if self:Health() <= 0 then
        self.IsDead = true
        self:EmitSound("npc/barnacle/barnacle_die1.wav", 94, 88, 1.0, CHAN_VOICE)
        if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
            BARNACLE_GIANT.EmitCaption(self, "[Sand Barnacle death groan]", 2.8, 1250, "240,210,140")
        end
        self:EmitSandDustBurst(160)
        self:ForceSpitOutAll()
        if IsValid(self.Stomach)  then self.Stomach:Remove()  end
        if IsValid(self.Bullseye) then self.Bullseye:Remove() end
        self:Remove()
    end
end

function ENT:OnRemove()
    self:ForceSpitOutAll()
    if IsValid(self.Stomach)  then self.Stomach:Remove()  end
    if IsValid(self.Bullseye) then self.Bullseye:Remove() end
end

function ENT:Think()

    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then
        self:NextThink(CurTime() + 0.25)
        return true
    end
    local now = CurTime()
    if self.IsDead then return end

    local state = self:GetSandState()
    local myPos = self:GetPos()
    local hasVictims = (self:CountLargeVictims() > 0 or self:CountHeadcrabVictims() > 0)

    if state == STATE_BURROWED then
        self:SetEmergeFrac(0)
        self:SetMouthOpen(0)
        self:UpdateOutsideTargetability(false)

        if hasVictims then
            self:SetSandState(STATE_DIGESTING)
            self:NextThink(now + 0.08)
            return true
        end

        -- 1. Check if any prey stepped onto the sand!
        if now >= self.NextTargetScan then
            self.NextTargetScan = now + 0.30
            local tgt = self:FindSandTarget()
            if IsValid(tgt) then
                self.StalkTarget   = tgt
                self.RoamTargetPos = nil
                self:SetSandState(STATE_STALKING)
                self:EmitSound("npc/antlion/digdown1.wav", 76, 86, 0.7, CHAN_BODY)
                if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
                    BARNACLE_GIANT.EmitCaption(self, "[Sand Barnacle burrowing toward prey]", 2.4, 1100, "240,210,140", "sand_stalk", 3.5)
                end
                self:NextThink(now + 0.06)
                return true
            end
        end

        -- 2. Idle Underground Relocate / Pop-Up! (Burrows deep & pops up at a fresh sand location!)
        if now >= (self.NextRelocate or 0) then
            self.NextRelocate = now + math.Rand(13.0, 22.0)
            local newSpot = self:FindRandomSandSpot(360, 920)
            if newSpot then
                self:EmitSandDustBurst(55)
                self:SetPos(newSpot)
                self.RoamTargetPos = nil
                self:EmitSandDustBurst(65)
                self:EmitSound("npc/antlion/digup1.wav", 74, 88, 0.55, CHAN_BODY)
                if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
                    BARNACLE_GIANT.EmitCaption(self, "[Sand Barnacle shifts beneath the sand]", 2.2, 850, "240,210,140", "sand_reloc", 5.0)
                end
                self:NextThink(now + 0.12)
                return true
            end
        end

        -- 3. Idle Underground Sand Roaming (quietly patrols across sand while waiting for prey!)
        if not self.RoamTargetPos and now >= (self.NextRoamPick or 0) then
            self.NextRoamPick  = now + math.Rand(3.5, 7.0)
            self.RoamTargetPos = self:FindRandomSandSpot(180, 540)
        end

        if self.RoamTargetPos then
            local delta = self.RoamTargetPos - myPos
            delta.z = 0
            local dist = delta:Length()
            if dist <= 32 then
                self.RoamTargetPos = nil
                self.NextRoamPick  = now + math.Rand(2.0, 4.5)
            else
                local dir = delta / dist
                local nextPos = myPos + dir * math.min(dist, SAND_ROAM_SPEED * 0.06)
                local onSand, tr = IsPosOnSand(nextPos, 120)
                if onSand and tr.Hit then
                    self:SetPos(tr.HitPos)
                    self:SetAngles(Angle(0, dir:Angle().y, 0))
                else
                    -- Reached edge of sand -> pick another sandy direction
                    self.RoamTargetPos = nil
                    self.NextRoamPick  = now + 1.0
                end
            end
        end

    elseif state == STATE_STALKING then
        self:SetEmergeFrac(0)
        self:SetMouthOpen(0)
        self:UpdateOutsideTargetability(false)

        local tgt = self.StalkTarget
        -- Antlion Rule: STOP chasing immediately if target steps OFF the sand!
        if not IsValid(tgt) or not BARNACLE_GIANT.CanGrabTarget(tgt, self) or not IsEntityOnSand(tgt) then
            self.StalkTarget = NULL
            self:SetSandState(STATE_BURROWED)
            self:NextThink(now + 0.15)
            return true
        end

        local tgtPos = tgt:GetPos()
        local delta  = tgtPos - myPos
        delta.z = 0
        local dist = delta:Length()

        if dist <= SAND_AMBUSH_DIST then
            -- Reached target -> telegraph with dense sand dust spray BEFORE lunging!
            self:SetSandState(STATE_TELEGRAPH)
            self.StateStart = now
            self.StateEnd   = now + 0.65
            self:EmitSandDustBurst(125)
            self:EmitSound("npc/antlion/digup1.wav", 88, 84, 0.95, CHAN_BODY)
            if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
                BARNACLE_GIANT.EmitCaption(self, "[Sand Barnacle erupting from sand!]", 2.2, 1150, "255,180,85", "sand_telegraph", 0.8)
            end
        else
            local dir = delta / math.max(1, dist)
            local step = math.min(dist, SAND_STALK_SPEED * 0.06)
            local nextPos = myPos + dir * step
            local onSand, tr = IsPosOnSand(nextPos, 115)
            if onSand and tr.Hit then
                self:SetPos(tr.HitPos)
                self:SetAngles(Angle(0, dir:Angle().y, 0))
                if now >= self.NextDustSnd then
                    self.NextDustSnd = now + 0.36
                    self:EmitSound("physics/surfaces/sand_impact_bullet1.wav", 76, math.random(78, 92), 0.7, CHAN_BODY)
                    self:EmitSandDustBurst(48)
                    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
                        BARNACLE_GIANT.EmitCaption(self, "[Sand shifting underfoot]", 2.0, 900, "240,210,140", "sand_shift", 2.4)
                    end
                end
            else
                -- Blocked by non-sand edge -> can burrow-relocate onto the sand closer to target!
                local nearTgtSand, nearTr = IsPosOnSand(tgtPos - dir * 180, 160)
                if nearTgtSand and nearTr.Hit then
                    self:SetPos(nearTr.HitPos)
                else
                    self.StalkTarget = NULL
                    self:SetSandState(STATE_BURROWED)
                end
            end
        end

    elseif state == STATE_TELEGRAPH then
        self:SetEmergeFrac(0.08)
        self:SetMouthOpen(0.3)
        self:UpdateOutsideTargetability(false)

        -- Stays LOCKED on the exact sand dust-burst spot (NO aimbot tracking — erupts right where you WERE standing!)
        if now >= self.NextDustSnd then
            self.NextDustSnd = now + 0.16
            self:EmitSandDustBurst(88)
        end

        if now >= self.StateEnd then
            -- LUNGE STRAIGHT OUT OF THAT LOCKED SAND SPOT WITH MOUTH WIDE OPEN!
            self:SetSandState(STATE_LUNGING)
            self.StateStart = now
            self.StateEnd   = now + 0.42
            self.LungeChecked = false
            self:EmitSandDustBurst(165)
            self:EmitSound("npc/barnacle/barnacle_bark1.wav", 94, 78, 1.0, CHAN_VOICE)
            self:EmitSound("npc/antlion/digup1.wav", 90, 96, 1.0, CHAN_BODY)
            if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
                BARNACLE_GIANT.EmitCaption(self, "[Sand Barnacle attack sound]", 2.5, 1200, "255,145,80", "sand_attack", 0.6)
            end
        end

    elseif state == STATE_LUNGING then
        local t = math.Clamp((now - self.StateStart) / 0.24, 0, 1)
        self:SetEmergeFrac(t)
        self:SetMouthOpen(1.0)
        self:UpdateOutsideTargetability(true)

        if not self.LungeChecked and t >= 0.65 then
            self.LungeChecked = true
            local caughtAny = false
            for _, ent in ipairs(ents.FindInSphere(myPos + Vector(0, 0, 56), SAND_GRAB_RADIUS)) do
                if BARNACLE_GIANT.CanGrabTarget(ent, self) and IsEntityOnSand(ent) then
                    if ent:IsPlayer() and not BARNACLE_GIANT.IsPlayerEatingEnabled() then
                        -- Global Eating OFF: Sand Barnacle bites the player for 50 damage instead of swallowing!
                        local dmg = DamageInfo()
                        dmg:SetDamage(50)
                        dmg:SetDamageType(DMG_SLASH)
                        dmg:SetAttacker(self)
                        dmg:SetInflictor(self)
                        dmg:SetDamagePosition(ent:WorldSpaceCenter())
                        ent:TakeDamageInfo(dmg)

                        local push = ent:GetPos() - myPos
                        push.z = 0
                        if push:LengthSqr() > 1 then push:Normalize() else push = Vector(1, 0, 0) end
                        ent:SetVelocity(push * 245 + Vector(0, 0, 150))
                        ent:ViewPunch(Angle(-12, math.Rand(-8, 8), 0))
                        self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 94, 86, 1.0, CHAN_WEAPON)
                        if BARNACLE_GIANT.EmitCaption then
                            BARNACLE_GIANT.EmitCaption(self, "[Sand Barnacle bite sound]", 2.2, 1200, "255,145,80", "sand_bite", 0.5)
                        end
                    else
                        if ent:IsPlayer() then
                            BARNACLE_GIANT.BeginGrab(ent, self)
                            BARNACLE_GIANT.EnterEatenState(ent, self, self.Stomach, 0)
                            caughtAny = true
                        elseif TBMG_IsNPC(ent) then
                            BARNACLE_GIANT.BeginNPCGrab(ent, self)
                            BARNACLE_GIANT.EnterNPCEaten(ent, self, self.Stomach)
                            caughtAny = true
                        end
                        self:EmitSound("npc/barnacle/barnacle_gulp1.wav", 92, 86, 1.0, CHAN_VOICE)
                        if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
                            BARNACLE_GIANT.EmitCaption(self, "[Sand Barnacle swallow sound]", 2.6, 1200, "255,145,80", "sand_swallow", 0.5)
                        end
                        if not self:HasCapacityFor(ent) then break end
                    end
                end
            end
            if caughtAny then
                self:SetSandState(STATE_DIGESTING)
                self:NextThink(now + 0.08)
                return true
            end
        end

        if now >= self.StateEnd then
            self:SetMouthOpen(0.1)
            self:SetSandState(STATE_RETRACTING)
            self.StateStart = now
            self.StateEnd   = now + 0.65
            self:EmitSound("npc/antlion/digdown1.wav", 82, 92, 0.85, CHAN_BODY)
            if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
                BARNACLE_GIANT.EmitCaption(self, "[Sand Barnacle burrows back underground]", 2.2, 1000, "240,210,140", "sand_retract", 1.5)
            end
        end

    elseif state == STATE_DIGESTING then
        self:SetEmergeFrac(0.62)
        self:SetMouthOpen(self:GetIsChewing() and 0.45 or 0.18)
        self:UpdateOutsideTargetability(true)

        if not hasVictims then
            self:SetSandState(STATE_RETRACTING)
            self.StateStart = now
            self.StateEnd   = now + 0.65
            self:EmitSound("npc/antlion/digdown1.wav", 82, 90, 0.85, CHAN_BODY)
            if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
                BARNACLE_GIANT.EmitCaption(self, "[Sand Barnacle burrows back underground]", 2.2, 1000, "240,210,140", "sand_retract", 1.5)
            end
        end

    elseif state == STATE_RETRACTING then
        local t = 1 - math.Clamp((now - self.StateStart) / 0.65, 0, 1)
        self:SetEmergeFrac(t)
        self:SetMouthOpen(0.05)
        self:UpdateOutsideTargetability(t > 0.25)

        if now >= self.StateEnd then
            self:SetEmergeFrac(0)
            self:SetSandState(STATE_BURROWED)
            self.StalkTarget = NULL
            self.NextTargetScan = now + 1.2
        end
    end

    self:NextThink(now + 0.06)
    return true
end
