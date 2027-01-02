AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "Delta"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

ENT.CameraFocusZ = 22
ENT.CameraDist   = 115

function ENT:SetupDataTables()
    -- 0=Idle/Crawl, 1=Pounce, 2=Headbutt, 3=Hold, 4=Dead
    self:NetworkVar("Int",    0, "MobState")
    self:NetworkVar("Int",    1, "StruggleCount")
    self:NetworkVar("Int",    2, "StruggleNeeded")
    self:NetworkVar("Float",  0, "StateStart")
    self:NetworkVar("Float",  1, "FlinchEnd")
    self:NetworkVar("Entity", 0, "TrappedVictim")
end
