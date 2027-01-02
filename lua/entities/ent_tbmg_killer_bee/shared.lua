AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "Killer Bee"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

function ENT:SetupDataTables()
    -- 0=Hover, 1=Chase, 2=StingDive, 3=Dead, 4=Telegraph (!)
    self:NetworkVar("Int",   0, "BeeState")
    self:NetworkVar("Float", 0, "StateStart")
    self:NetworkVar("Float", 1, "AimYaw")
end
