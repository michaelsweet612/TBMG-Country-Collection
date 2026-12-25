AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "Giant Frog"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

function ENT:SetupDataTables()
    -- States:
    -- 0 = Idle
    -- 1 = Stare (spotted prey, staring intently for ~2.2s before striking!)
    -- 2 = TongueOut (ultra-fast red tongue shoots out!)
    -- 3 = TongueReel (ultra-fast whip-reel pulling victim straight into mouth!)
    -- 4 = InMouth (slowly opening & closing mouth, very slow damage, punch & kick to escape!)
    -- 5 = Swallowing (dramatic gulp down the throat into the belly!)
    -- 6 = Swallowed (mouth closed, belly swollen — HEAVY digestion damage starts! Punch & kick from inside!)
    -- 7 = SpitOut (gagging recovery after victim escapes)
    -- 8 = Dead
    -- 9 = Hopping (athletic frog crouch & parabolic leap toward prey!)
    self:NetworkVar("Int",    0, "FrogState")
    self:NetworkVar("Int",    1, "StruggleCount")
    self:NetworkVar("Int",    2, "StruggleNeeded")
    self:NetworkVar("Int",    3, "LastBumpZone")
    self:NetworkVar("Int",    4, "BumpSeq")
    self:NetworkVar("Float",  0, "StateStart")
    self:NetworkVar("Float",  1, "AimYaw")
    self:NetworkVar("Float",  2, "AimPitch")
    self:NetworkVar("Float",  3, "JawOpen")
    self:NetworkVar("Float",  4, "LastBumpTime")
    self:NetworkVar("Float",  5, "FlinchEnd")
    self:NetworkVar("Entity", 0, "TrappedVictim")
    self:NetworkVar("Entity", 1, "StareTarget")
    self:NetworkVar("Vector", 0, "TongueTarget")
    self:NetworkVar("Vector", 1, "HopStart")
    self:NetworkVar("Vector", 2, "HopEnd")
end

-- Lock player movement while hooked by the Giant Frog's tongue or held inside its mouth/belly
hook.Add("StartCommand", "TBMG_GiantFrogLockCmd", function(ply, cmd)
    if not IsValid(ply) or not ply:Alive() then return end
    if not ply:GetNWBool("TBMG_FrogTrapped", false) then return end
    cmd:ClearMovement()
    cmd:RemoveKey(IN_DUCK)
    cmd:RemoveKey(IN_SPEED)
end)
