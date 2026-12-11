AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- THE BLACK FIGURE — Completely Unlit Pitch-Black G-Man Stalker
-- ============================================================================
-- Watches the player silently from a distant vantage point.
-- Vanishes instantaneously if the player gets too close or shoots it.
-- Respects ai_disabled and ai_ignoreplayers!

local VANISH_CLOSE_DIST  = 540
local VANISH_RUSH_DIST   = 680
local MAX_AUTO_LIFETIME  = 95.0

function ENT:Initialize()
    self:SetModel("models/player/gman_high.mdl")
    self:SetSolid(SOLID_BBOX)
    self:SetCollisionBounds(Vector(-16, -16, 0), Vector(16, 16, 72))
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionGroup(COLLISION_GROUP_DEBRIS_TRIGGER)
    self:DrawShadow(false)
    self:AddEffects(EF_NOSHADOW)

    -- Pitch black on server as well (client overrides with UnlitGeneric pure-black material)
    self:SetColor(Color(0, 0, 0, 255))
    self:SetRenderMode(RENDERMODE_NORMAL)

    -- Calm, uncanny standing idle animation (no suitcase!)
    local seq = self:LookupSequence("idle_all_01")
    if seq < 0 then seq = self:LookupSequence("idle_subtle") end
    if seq < 0 then seq = self:LookupSequence("idle") end
    if seq < 0 then seq = 0 end
    self:ResetSequence(seq)
    self:SetPlaybackRate(0.65)

    self.SpawnTime     = CurTime()
    self.IsAutoSpawned = self.IsAutoSpawned or false
    self.NextThinkTime = CurTime() + 0.1
end

function ENT:OnTakeDamage(dmg)
    -- If shot or damaged, vanish immediately without blood or noise
    if IsValid(self) and not (TBMG_IsAIDisabled and TBMG_IsAIDisabled()) then
        self:Remove()
    end
end

function ENT:Think()
    local now = CurTime()

    -- Advance idle animation smoothly
    self:FrameAdvance(FrameTime())

    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then
        self:NextThink(now + 0.15)
        return true
    end

    if TBMG_IgnorePlayers and TBMG_IgnorePlayers() then
        self:NextThink(now + 0.25)
        return true
    end

    local myPos = self:GetPos()
    local myEye = myPos + Vector(0, 0, 64)
    local nearestPly = nil
    local nearestDistSqr = math.huge

    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Alive() then
            local pPos = ply:GetPos()
            local dSqr = myPos:DistToSqr(pPos)

            -- Instant vanish if player gets too close!
            if dSqr <= (VANISH_CLOSE_DIST * VANISH_CLOSE_DIST) then
                self:Remove()
                return true
            end

            -- Also vanish slightly sooner if the player is actively sprinting straight toward it while staring at it
            if dSqr <= (VANISH_RUSH_DIST * VANISH_RUSH_DIST) then
                local vel = ply:GetVelocity()
                local toMe = (myEye - ply:EyePos()):GetNormalized()
                if ply:GetAimVector():Dot(toMe) > 0.72 and vel:Length2D() > 175 and vel:GetNormalized():Dot(toMe) > 0.55 then
                    self:Remove()
                    return true
                end
            end

            if dSqr < nearestDistSqr then
                nearestDistSqr = dSqr
                nearestPly = ply
            end
        end
    end

    -- Silently rotate to stare directly at the nearest player
    if IsValid(nearestPly) then
        local dir = (nearestPly:GetPos() - myPos)
        dir.z = 0
        if dir:LengthSqr() > 1 then
            local targetAng = dir:Angle()
            local curAng = self:GetAngles()
            curAng.y = math.ApproachAngle(curAng.y, targetAng.y, 4.5)
            curAng.p = 0
            curAng.r = 0
            self:SetAngles(curAng)
        end
    end

    -- Auto-spawned stalkers silently vanish after a while so they can reappear from a new angle
    if self.IsAutoSpawned and (now - (self.SpawnTime or now)) > MAX_AUTO_LIFETIME then
        self:Remove()
        return true
    end

    self:NextThink(now + 0.05)
    return true
end
