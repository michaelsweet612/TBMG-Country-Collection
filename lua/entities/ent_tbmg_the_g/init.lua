AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- THE G-MAN — Manual-Spawn G-Man Who Speaks HL2 Voice Lines & Assigns Missions
-- ============================================================================
-- Does NOT spawn naturally by default (manual spawn from Spawnmenu; optional
-- OFF-by-default toggle in Context Menu).
-- Uses verified stock HL2 G-Man voice lines and assigns tracked random tasks!
-- Respects ai_disabled and ai_ignoreplayers!

local GMAN_ASSIGN_VO = {
    "vo/gman_misc/gman_riseshine.wav",
    "vo/gman_misc/gman_02.wav",
    "vo/gman_misc/gman_03.wav",
    "vo/gman_misc/gman_04.wav",
    "vo/citadel/gman_exit01.wav",
    "vo/citadel/gman_exit02.wav",
    "vo/citadel/gman_exit04.wav",
    "vo/citadel/gman_exit06.wav",
    "vo/citadel/gman_exit08.wav",
}

function ENT:Initialize()
    self.PrintName = "The G-Man"
    self:SetNWString("PrintName", "The G-Man")
    self:SetModel("models/gman_high.mdl")
    self:SetSolid(SOLID_BBOX)
    self:SetCollisionBounds(Vector(-16, -16, 0), Vector(16, 16, 72))
    self:SetMoveType(MOVETYPE_NONE)
    self:SetUseType(SIMPLE_USE)

    local seq = self:LookupSequence("idle_subtle")
    if seq < 0 then seq = self:LookupSequence("idle") end
    if seq < 0 then seq = 0 end
    self:ResetSequence(seq)
    self:SetPlaybackRate(0.85)

    self.NextSpeakTime  = CurTime() + 1.2
    self.NextAutoOffer  = CurTime() + 2.5
    self.IsAutoSpawned  = self.IsAutoSpawned or false
end

function ENT:SpeakLine(snd)
    local now = CurTime()
    if now < (self.NextSpeakTime or 0) then return end
    self.NextSpeakTime = now + 4.5
    local clip = snd or GMAN_ASSIGN_VO[math.random(1, #GMAN_ASSIGN_VO)]
    self:EmitSound(clip, 80, 100, 1.0)
end

function ENT:Use(activator)
    if not IsValid(activator) or not activator:IsPlayer() then return end
    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then return end

    self:SpeakLine()
    if TBMG_Figures and TBMG_Figures.AssignRandomGTask then
        TBMG_Figures.AssignRandomGTask(activator, self, true)
    end
end

function ENT:Think()
    local now = CurTime()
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
    local nearestPly = nil
    local nearestDistSqr = 900 * 900

    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Alive() then
            local dSqr = myPos:DistToSqr(ply:GetPos())
            if dSqr < nearestDistSqr then
                nearestDistSqr = dSqr
                nearestPly = ply
            end
        end
    end

    if IsValid(nearestPly) then
        local dir = nearestPly:GetPos() - myPos
        dir.z = 0
        if dir:LengthSqr() > 1 then
            local targetAng = dir:Angle()
            local curAng = self:GetAngles()
            curAng.y = math.ApproachAngle(curAng.y, targetAng.y, 4.0)
            curAng.p = 0
            curAng.r = 0
            self:SetAngles(curAng)
        end

        -- When a player walks right up and doesn't already have an active task, speak and assign one!
        if nearestDistSqr <= (155 * 155) and now >= (self.NextAutoOffer or 0) then
            if TBMG_Figures and TBMG_Figures.HasActiveGTask and not TBMG_Figures.HasActiveGTask(nearestPly) then
                self.NextAutoOffer = now + 8.0
                self:SpeakLine()
                TBMG_Figures.AssignRandomGTask(nearestPly, self, false)
            end
        end
    end

    self:NextThink(now + 0.05)
    return true
end
