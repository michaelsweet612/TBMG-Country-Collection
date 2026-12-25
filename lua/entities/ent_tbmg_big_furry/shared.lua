AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "The Big Furry"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

function ENT:SetupDataTables()
    -- States:
    -- 0 = Idle / Patrol
    -- 1 = Chase (striding toward target)
    -- 2 = Pickup (reaching down with giant paw & lifting player up to mouth)
    -- 3 = InMouth (tossing player around inside mouth — 10 punches to escape!)
    -- 4 = Throat (slowly swallowing down the neck — 20 punches to escape!)
    -- 5 = Belly (landed in stomach/belly — 45 punches to escape!)
    -- 6 = SpitOut (coughing/releasing victim after escape)
    -- 7 = SitDrop (dropping down into seated pose onto player!)
    -- 8 = Sitting (sitting squarely on top of player — 12 punches to shove free!)
    -- 9 = StandUp (standing back up after sitting)
    -- 10 = Dead
    self:NetworkVar("Int",    0, "FurryState")
    self:NetworkVar("Int",    1, "StruggleCount")
    self:NetworkVar("Int",    2, "StruggleNeeded")
    self:NetworkVar("Int",    3, "LastBumpZone")
    self:NetworkVar("Int",    4, "BumpSeq")
    self:NetworkVar("Float",  0, "StateStart")
    self:NetworkVar("Float",  1, "AimYaw")
    self:NetworkVar("Float",  2, "AimPitch")
    self:NetworkVar("Float",  3, "JawOpen")
    self:NetworkVar("Float",  4, "MoveSpeed")
    self:NetworkVar("Float",  5, "ThroatProg")
    self:NetworkVar("Float",  6, "LastBumpTime")
    self:NetworkVar("Float",  7, "FlinchEnd")
    self:NetworkVar("Entity", 0, "TrappedVictim")
    self:NetworkVar("Entity", 1, "TargetEnt")
end

-- Lock player movement while grabbed, inside mouth/neck/belly, or sat on by The Big Furry
hook.Add("StartCommand", "TBMG_BigFurryLockCmd", function(ply, cmd)
    if not IsValid(ply) or not ply:Alive() then return end
    if not ply:GetNWBool("TBMG_BigFurryTrapped", false) then return end
    cmd:ClearMovement()
    cmd:RemoveKey(IN_DUCK)
    cmd:RemoveKey(IN_SPEED)
end)
