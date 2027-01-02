AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "The Hungry Housewife"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

-- Frames her towering face, wide-open mouth, and giant manicured hand cleanly while grabbed!
ENT.CameraFocusZ = 212
ENT.CameraDist   = 235

function ENT:SetupDataTables()
    -- 0=Stalk, 1=SweepGrab, 2=FistSlam, 3=HandHold, 4=MouthHold, 5=Swallow, 6=Dead
    self:NetworkVar("Int",    0, "MobState")
    self:NetworkVar("Int",    1, "StruggleCount")
    self:NetworkVar("Int",    2, "StruggleNeeded")
    self:NetworkVar("Float",  0, "StateStart")
    self:NetworkVar("Float",  1, "FlinchEnd")
    self:NetworkVar("Bool",   0, "IsWalking")
    self:NetworkVar("Entity", 0, "TrappedVictim")
end
