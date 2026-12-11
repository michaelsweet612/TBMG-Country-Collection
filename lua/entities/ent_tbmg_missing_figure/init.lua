AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- THE MISSING FIGURE — Corrupt Missing-Texture G-Man Anomaly
-- ============================================================================
-- 1. Rendered in classic Source pink/black missing textures (`debug/debugempty`).
-- 2. Any simple prop it touches is stripped to missing textures (NEVER touches
--    the map/worldspawn, NEVER touches players, NPCs, or weapons!).
-- 3. Quietly breaks glass right next to distracted players, governed by the
--    Player Awareness System in `sv_tbmg_figures.lua` (backs off for 2-5 min
--    once the player becomes aware, then returns when they stop paying attention).
-- 4. Respects ai_disabled and ai_ignoreplayers!

local CORRUPTIBLE_PROPS = {
    prop_physics             = true,
    prop_physics_multiplayer = true,
    prop_physics_override    = true,
    prop_dynamic             = true,
    prop_dynamic_override    = true,
    prop_ragdoll             = true,
}

local WALK_SPEED = 72
local TOUCH_RADIUS = 52

local function CanCorruptProp(ent)
    if not IsValid(ent) then return false end
    if ent:IsWorld() or ent:IsPlayer() or ent:IsNPC() or ent:IsWeapon() or ent:IsVehicle() then return false end
    local cls = ent:GetClass()
    if cls == "worldspawn" or not CORRUPTIBLE_PROPS[cls] then return false end
    if ent.TBMG_MissingCorrupted then return false end
    return true
end

local function CorruptPropTexture(ent)
    if not CanCorruptProp(ent) then return false end

    -- Save original materials so the Context Menu "Restore Corrupted Prop Textures" button can undo it
    ent.TBMG_OrigMaterial = ent:GetMaterial() or ""
    ent.TBMG_OrigSubMaterials = {}
    local mats = ent:GetMaterials()
    if istable(mats) then
        for i = 0, math.min(#mats - 1, 15) do
            ent.TBMG_OrigSubMaterials[i] = ent:GetSubMaterial(i) or ""
            ent:SetSubMaterial(i, "debug/debugempty")
        end
    end

    ent:SetMaterial("debug/debugempty")
    ent.TBMG_MissingCorrupted = true
    ent:EmitSound("buttons/button11.wav", 52, math.random(55, 72), 0.35)
    return true
end

function ENT:Initialize()
    self:SetModel("models/player/gman_high.mdl")
    self:SetMaterial("debug/debugempty")
    self:SetSolid(SOLID_BBOX)
    self:SetCollisionBounds(Vector(-16, -16, 0), Vector(16, 16, 72))
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionGroup(COLLISION_GROUP_PASSABLE_DOOR)
    self:SetTrigger(true)

    local seq = self:LookupSequence("idle_all_01")
    if seq < 0 then seq = self:LookupSequence("idle_subtle") end
    if seq < 0 then seq = 0 end
    self:ResetSequence(seq)
    self:SetPlaybackRate(0.85)

    self.CurrentSeq      = "idle"
    self.WanderTarget    = nil
    self.NextPickTarget  = CurTime() + 1.0
    self.NextTouchScan   = CurTime() + 0.25
    self.NextGlassCheck  = CurTime() + 2.0
    self.LastThinkTime   = CurTime()
    self.SpawnTime       = CurTime()
    self.IsAutoSpawned   = self.IsAutoSpawned or false
end

function ENT:StartTouch(ent)
    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then return end
    CorruptPropTexture(ent)
end

function ENT:SetAnimMode(mode)
    if self.CurrentSeq == mode then return end
    self.CurrentSeq = mode
    if mode == "walk" then
        local seq = self:LookupSequence("walk_all")
        if seq < 0 then seq = self:LookupSequence("walk") end
        if seq >= 0 then
            self:ResetSequence(seq)
            self:SetPlaybackRate(0.85)
        end
    else
        local seq = self:LookupSequence("idle_all_01")
        if seq < 0 then seq = self:LookupSequence("idle_subtle") end
        if seq < 0 then seq = 0 end
        self:ResetSequence(seq)
        self:SetPlaybackRate(0.75)
    end
end

function ENT:PickNextTarget(now)
    local myPos = self:GetPos()

    -- Priority 1: Walk toward a nearby uncorrupted simple prop to touch and corrupt it
    local bestProp = nil
    local bestDistSqr = 680 * 680
    for _, ent in ipairs(ents.FindInSphere(myPos, 680)) do
        if CanCorruptProp(ent) then
            local dSqr = myPos:DistToSqr(ent:GetPos())
            if dSqr < bestDistSqr then
                bestDistSqr = dSqr
                bestProp = ent
            end
        end
    end

    if IsValid(bestProp) then
        self.TargetProp = bestProp
        self.WanderTarget = bestProp:GetPos()
        self.NextPickTarget = now + 5.0
        return
    end

    self.TargetProp = nil

    -- Priority 2: Quietly roam nearby on solid ground
    for _ = 1, 8 do
        local ang = math.Rand(0, math.pi * 2)
        local dist = math.Rand(140, 380)
        local cand = myPos + Vector(math.cos(ang) * dist, math.sin(ang) * dist, 48)
        local tr = util.TraceLine({
            start  = cand,
            endpos = cand - Vector(0, 0, 180),
            mask   = MASK_SOLID_BRUSHONLY,
        })
        if tr.Hit and not tr.StartSolid and tr.HitNormal.z > 0.65 then
            self.WanderTarget = tr.HitPos
            self.NextPickTarget = now + math.Rand(4.0, 8.5)
            return
        end
    end

    self.WanderTarget = nil
    self.NextPickTarget = now + 3.0
end

function ENT:Think()
    local now = CurTime()
    local dt = math.Clamp(now - (self.LastThinkTime or now), 0.01, 0.2)
    self.LastThinkTime = now

    self:FrameAdvance(dt)

    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then
        self:SetAnimMode("idle")
        self:NextThink(now + 0.15)
        return true
    end

    local myPos = self:GetPos()

    -- Touch/proximity prop corruption (simple props ONLY)
    if now >= self.NextTouchScan then
        self.NextTouchScan = now + 0.25
        for _, ent in ipairs(ents.FindInSphere(myPos + Vector(0, 0, 36), TOUCH_RADIUS)) do
            CorruptPropTexture(ent)
        end
    end

    -- Stealth glass-breaking check (governed by Player Awareness System!)
    if now >= self.NextGlassCheck then
        self.NextGlassCheck = now + 1.5
        if TBMG_Figures and TBMG_Figures.TryStealthGlassBreak and not (TBMG_IgnorePlayers and TBMG_IgnorePlayers()) then
            TBMG_Figures.TryStealthGlassBreak(self)
        end
    end

    -- Target selection & eerie slow movement
    if IsValid(self.TargetProp) then
        if self.TargetProp.TBMG_MissingCorrupted then
            self.TargetProp = nil
            self.WanderTarget = nil
            self.NextPickTarget = now + 0.8
        else
            self.WanderTarget = self.TargetProp:GetPos()
        end
    end

    if (not self.WanderTarget) and now >= self.NextPickTarget then
        self:PickNextTarget(now)
    end

    if self.WanderTarget then
        local toTarget = self.WanderTarget - myPos
        toTarget.z = 0
        local dist = toTarget:Length()

        if dist < 34 then
            self.WanderTarget = nil
            self.TargetProp = nil
            self:SetAnimMode("idle")
            self.NextPickTarget = now + math.Rand(1.5, 4.0)
        else
            local dir = toTarget / dist
            local stepPos = myPos + dir * (WALK_SPEED * dt)

            -- Wall check
            local wallTr = util.TraceHull({
                start  = myPos + Vector(0, 0, 24),
                endpos = stepPos + Vector(0, 0, 24),
                mins   = Vector(-14, -14, 0),
                maxs   = Vector(14, 14, 46),
                filter = function(e)
                    if e == self then return false end
                    if CORRUPTIBLE_PROPS[e:GetClass()] then
                        CorruptPropTexture(e)
                        return false
                    end
                    return true
                end,
                mask = MASK_SOLID,
            })

            if wallTr.Hit then
                self.WanderTarget = nil
                self.TargetProp = nil
                self:SetAnimMode("idle")
                self.NextPickTarget = now + 1.0
            else
                -- Snap smoothly to ground
                local gTr = util.TraceLine({
                    start  = stepPos + Vector(0, 0, 36),
                    endpos = stepPos - Vector(0, 0, 72),
                    mask   = MASK_SOLID_BRUSHONLY,
                })
                if gTr.Hit and not gTr.StartSolid then
                    stepPos.z = gTr.HitPos.z
                    self:SetPos(stepPos)
                    local targetAng = dir:Angle()
                    local curAng = self:GetAngles()
                    curAng.y = math.ApproachAngle(curAng.y, targetAng.y, 180 * dt)
                    curAng.p = 0
                    curAng.r = 0
                    self:SetAngles(curAng)
                    self:SetAnimMode("walk")
                else
                    self.WanderTarget = nil
                    self:SetAnimMode("idle")
                    self.NextPickTarget = now + 1.0
                end
            end
        end
    else
        self:SetAnimMode("idle")
    end

    self:NextThink(now + 0.05)
    return true
end
