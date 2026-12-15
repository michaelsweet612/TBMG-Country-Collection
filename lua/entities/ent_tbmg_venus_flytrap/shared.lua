AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "Venus Flytrap"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

function ENT:SetupDataTables()
    -- States: 0 = Idle, 1 = Coil/OpenWide, 2 = LungeSnap, 3 = ChompingVictim, 4 = SpitOut, 5 = Dizzy, 6 = Dead
    self:NetworkVar("Int",    0, "TrapState")
    self:NetworkVar("Int",    1, "StruggleCount")
    self:NetworkVar("Int",    2, "StruggleNeeded")
    self:NetworkVar("Int",    3, "LastBumpZone")   -- 1=Roof, 2=LeftSide, 3=RightSide, 4=Bottom, 5=UpperLeft, 6=UpperRight
    self:NetworkVar("Int",    4, "BumpSeq")
    self:NetworkVar("Float",  0, "StateStart")
    self:NetworkVar("Float",  1, "AimYaw")
    self:NetworkVar("Float",  2, "JawOpen")        -- 0 = slammed shut, 1 = wide gaping open showing uvula!
    self:NetworkVar("Float",  3, "LastBumpTime")
    self:NetworkVar("Float",  4, "FlinchEnd")
    self:NetworkVar("Entity", 0, "TrappedVictim")
    self:NetworkVar("Vector", 0, "StrikePos")
end

-- Lock player movement while trapped inside the Venus Flytrap's closed jaws (Click / Punch / Jump to struggle free!)
hook.Add("StartCommand", "TBMG_VenusFlytrapLockCmd", function(ply, cmd)
    if not IsValid(ply) or not ply:Alive() then return end
    if not ply:GetNWBool("TBMG_VenusTrapped", false) then return end
    cmd:ClearMovement()
    cmd:RemoveKey(IN_DUCK)
    cmd:RemoveKey(IN_SPEED)
end)
