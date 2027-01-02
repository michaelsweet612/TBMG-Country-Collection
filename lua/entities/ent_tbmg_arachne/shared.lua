AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "Arachne"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

ENT.CameraFocusZ = 52
ENT.CameraDist   = 185

function ENT:SetupDataTables()
    -- 0=Skitter, 1=WebCharge, 2=SpiderSlash, 3=WebCocoonHold, 4=Dead
    self:NetworkVar("Int",    0, "MobState")
    self:NetworkVar("Int",    1, "StruggleCount")
    self:NetworkVar("Int",    2, "StruggleNeeded")
    self:NetworkVar("Float",  0, "StateStart")
    self:NetworkVar("Float",  1, "FlinchEnd")
    self:NetworkVar("Entity", 0, "TrappedVictim")
end
