AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "Honey Bee"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

ENT.CameraFocusZ = 34
ENT.CameraDist   = 130

function ENT:SetupDataTables()
    -- 0=Hover, 1=Chase, 2=HeartTelegraph, 3=RushTelegraph(!), 4=Dive, 5=PackHugHold, 6=Dead
    self:NetworkVar("Int",    0, "BeeState")
    self:NetworkVar("Int",    1, "StruggleCount")
    self:NetworkVar("Int",    2, "StruggleNeeded")
    self:NetworkVar("Float",  0, "StateStart")
    self:NetworkVar("Float",  1, "AimYaw")
    self:NetworkVar("Entity", 0, "TrappedVictim")
end
