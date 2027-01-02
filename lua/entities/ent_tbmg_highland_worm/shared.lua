AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "Highland Worm"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

ENT.CameraFocusZ = 105
ENT.CameraDist   = 285

function ENT:SetupDataTables()
    -- States:
    -- 0 = Idle
    -- 1 = WindupCanyon (telegraphed rear-back before Canyon/Cliff Crunch!)
    -- 2 = LungeCrunch (massive jawed forward lunge chomp!)
    -- 3 = SpitSaliva (spits sweeping fan of slime globs!)
    -- 4 = HoldingPrey (chewing/holding grabbed player in jawed maw — spam to escape!)
    -- 5 = BurrowDown (Phase 2: dives straight down into the earth!)
    -- 6 = Underground (Phase 2: stalks invisibly below ground with tremor dust!)
    -- 7 = SeismicErupt (Phase 2: bursts violently upward in Seismic Crunch!)
    -- 8 = Recover (brief roar/cooldown)
    -- 9 = Dead
    self:NetworkVar("Int",    0, "WormState")
    self:NetworkVar("Int",    1, "Phase")
    self:NetworkVar("Int",    2, "StruggleCount")
    self:NetworkVar("Int",    3, "StruggleNeeded")
    self:NetworkVar("Float",  0, "StateStart")
    self:NetworkVar("Float",  1, "BossHealth")
    self:NetworkVar("Float",  2, "BossMaxHealth")
    self:NetworkVar("Float",  3, "LungeReach")
    self:NetworkVar("Float",  4, "FlinchEnd")
    self:NetworkVar("Entity", 0, "TrappedVictim")
end

function ENT:GetPhaseLabel()
    if self:GetWormState() == 6 or self:GetWormState() == 5 or self:GetWormState() == 7 then
        return "PHASE 2: SEISMIC BURROW"
    end
    return (self:GetPhase() >= 2) and "PHASE 2: ENRAGED" or "PHASE 1"
end
