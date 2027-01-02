AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "Highland Worm"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

ENT.CameraFocusZ = 195
ENT.CameraDist   = 480

function ENT:SetupDataTables()
    -- States:
    -- 0  = Idle
    -- 1  = Windup (telegraphed rear-back before Canyon Crunch or Cliff Crunch!)
    -- 2  = LungeCrunch (massive jawed forward lunge chomp!)
    -- 3  = SpitSaliva (spits wide sweeping fan of Slimy green saliva globs!)
    -- 4  = HoldingPrey (chewing/holding grabbed player in colossal maw — spam to escape!)
    -- 5  = BurrowDown (Phase 2: dives deep down into the earth!)
    -- 6  = Underground (Phase 2: stalks invisibly below ground with tremor dust!)
    -- 7  = SeismicErupt (Phase 2: bursts violently upward in Seismic Crunch multi-lunge!)
    -- 8  = Recover (brief roar/cooldown)
    -- 9  = Dead
    -- 10 = LeapPrep (Phase 2: coils full 950u body to leap!)
    -- 11 = Leap (Phase 2: vaults full super-long worm in giant arc across arena!)
    self:NetworkVar("Int",    0, "WormState")
    self:NetworkVar("Int",    1, "Phase")
    self:NetworkVar("Int",    2, "StruggleCount")
    self:NetworkVar("Int",    3, "StruggleNeeded")
    self:NetworkVar("Int",    4, "SwallowedCount")
    self:NetworkVar("Float",  0, "StateStart")
    self:NetworkVar("Float",  1, "BossHealth")
    self:NetworkVar("Float",  2, "BossMaxHealth")
    self:NetworkVar("Float",  3, "LungeReach")
    self:NetworkVar("Float",  4, "FlinchEnd")
    self:NetworkVar("Vector", 0, "LeapStart")
    self:NetworkVar("Vector", 1, "LeapEnd")
    self:NetworkVar("Entity", 0, "TrappedVictim")
end

function ENT:GetPhaseLabel()
    local st = self:GetWormState()
    if st == 5 or st == 6 or st == 7 then
        return "PHASE 2: SEISMIC CRUNCH"
    end
    if st == 10 or st == 11 then
        return "PHASE 2: COLOSSAL LEAP"
    end
    if st == 1 or st == 2 then
        return (self:GetLungeReach() >= 0.72) and "CLIFF CRUNCH!" or "CANYON CRUNCH!"
    end
    if st == 3 then
        return "SALIVA SPIT SWEEP"
    end
    return (self:GetPhase() >= 2) and "PHASE 2: ENRAGED" or "PHASE 1"
end

function ENT:GetBossHint()
    local st = self:GetWormState()
    if st == 10 or st == 11 then
        return "HIGHLAND WORM IS LEAPING ACROSS THE ARENA — WATCH THE LANDING ZONE!"
    end
    if st == 6 then
        return "TREMOR UNDERFOOT — DODGE THE SEISMIC CRUNCH ERUPTION!"
    end
    return ""
end
