AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "Dryad"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

ENT.CameraFocusZ = 48
ENT.CameraDist   = 185

function ENT:SetupDataTables()
    -- 0=Glide, 1=MudEruption, 2=MudRain, 3=MudEngulf, 4=Dead
    self:NetworkVar("Int",    0, "MobState")
    self:NetworkVar("Int",    1, "StruggleCount")
    self:NetworkVar("Int",    2, "StruggleNeeded")
    self:NetworkVar("Float",  0, "StateStart")
    self:NetworkVar("Float",  1, "FlinchEnd")
    self:NetworkVar("Entity", 0, "TrappedVictim")
end
