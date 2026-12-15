AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "Deku Like"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

function ENT:SetupDataTables()
    -- States:
    -- 0 = Idle (Closed small golden top pod)
    -- 1 = OpenWide (Head swells much bigger when target/bomb is above!)
    -- 2 = Chomping (Swallowed 1 victim — rhythmic chewing + struggle escape, no custom stomach!)
    -- 3 = SpitOut (Launches escaped/dead victim high out the top)
    -- 4 = BombSwallow (Swallowed an explosive — swells glowing orange-red then detonates!)
    -- 5 = Dead
    self:NetworkVar("Int",    0, "DekuState")
    self:NetworkVar("Int",    1, "StruggleCount")
    self:NetworkVar("Int",    2, "StruggleNeeded")
    self:NetworkVar("Int",    3, "LastBumpZone")
    self:NetworkVar("Int",    4, "BumpSeq")
    self:NetworkVar("Float",  0, "StateStart")
    self:NetworkVar("Float",  1, "HeadExpand")    -- 0 = closed tight pod, 1 = huge swollen open maw!
    self:NetworkVar("Float",  2, "LastBumpTime")
    self:NetworkVar("Float",  3, "FlinchEnd")
    self:NetworkVar("Float",  4, "BombExplodeAt")
    self:NetworkVar("Entity", 0, "TrappedVictim")
end

-- Lock player movement while trapped inside a Deku Like (mash Click / E / Space to burst out!)
hook.Add("StartCommand", "TBMG_DekuLikeLockCmd", function(ply, cmd)
    if not IsValid(ply) or not ply:Alive() then return end
    if not ply:GetNWBool("TBMG_DekuTrapped", false) then return end
    cmd:ClearMovement()
    cmd:RemoveKey(IN_DUCK)
    cmd:RemoveKey(IN_SPEED)
end)
