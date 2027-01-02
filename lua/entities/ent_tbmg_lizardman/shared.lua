AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "Lizardman"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

ENT.CameraFocusZ = 52
ENT.CameraDist   = 175

function ENT:SetupDataTables()
    -- 0=March, 1=AxeWindup, 2=AxeSwing, 3=Tackle, 4=Leap, 5=GrabHold, 6=Stagger, 7=Dead
    self:NetworkVar("Int",    0, "MobState")
    self:NetworkVar("Int",    1, "StruggleCount")
    self:NetworkVar("Int",    2, "StruggleNeeded")
    self:NetworkVar("Float",  0, "StateStart")
    self:NetworkVar("Float",  1, "FlinchEnd")
    self:NetworkVar("Bool",   0, "ShieldBroken")
    self:NetworkVar("Entity", 0, "TrappedVictim")
end
