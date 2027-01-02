AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "Lizardman General"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

ENT.CameraFocusZ = 66
ENT.CameraDist   = 210

function ENT:SetupDataTables()
    -- 0=March, 1=ComboCleave, 2=ShieldBash, 3=LeapSlam, 4=GoreTackle, 5=WarlordHold, 6=Stagger, 7=Dead
    self:NetworkVar("Int",    0, "MobState")
    self:NetworkVar("Int",    1, "StruggleCount")
    self:NetworkVar("Int",    2, "StruggleNeeded")
    self:NetworkVar("Float",  0, "StateStart")
    self:NetworkVar("Float",  1, "FlinchEnd")
    self:NetworkVar("Bool",   0, "ShieldBroken")
    self:NetworkVar("Entity", 0, "TrappedVictim")
end
