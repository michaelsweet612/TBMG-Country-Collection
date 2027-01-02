AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "Queen Bee"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

ENT.CameraFocusZ = 75
ENT.CameraDist   = 230

function ENT:SetupDataTables()
    -- States:
    -- 0 = Hover
    -- 1 = SummonSwarm (calls Killer Bee minions!)
    -- 2 = SwoopBite (fast close-range bite/slash lunge!)
    -- 3 = HoneyGrab (holding prey in golden honey grip — spam to break free!)
    -- 4 = RiseSlamUp (rises high into the air above target!)
    -- 5 = RiseSlamDown (slams violently down with golden shockwave!)
    -- 6 = Dead
    self:NetworkVar("Int",    0, "QueenState")
    self:NetworkVar("Int",    1, "Phase")
    self:NetworkVar("Int",    2, "StruggleCount")
    self:NetworkVar("Int",    3, "StruggleNeeded")
    self:NetworkVar("Float",  0, "StateStart")
    self:NetworkVar("Float",  1, "BossHealth")
    self:NetworkVar("Float",  2, "BossMaxHealth")
    self:NetworkVar("Float",  3, "FlinchEnd")
    self:NetworkVar("Vector", 0, "SlamTarget")
    self:NetworkVar("Entity", 0, "TrappedVictim")
end

function ENT:GetPhaseLabel()
    local st = self:GetQueenState()
    if st == 1 then return "HIVE SWARM SUMMON" end
    if st == 4 or st == 5 then return "ROYAL SLAM" end
    return (self:GetPhase() >= 2) and "PHASE 2: ROYAL FURY" or "PHASE 1: HIVE QUEEN"
end
