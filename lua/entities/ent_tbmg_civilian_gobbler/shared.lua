AddCSLuaFile()

ENT.Type                  = "anim"
ENT.Base                  = "base_anim"
ENT.PrintName             = "Civilian Gobbler"
ENT.Author                = "TbMg's Country Collection"
ENT.Category              = "TbMg's Country Collection"
ENT.Spawnable             = false
ENT.AdminOnly             = false
ENT.AutomaticFrameAdvance = true
ENT.RenderGroup           = RENDERGROUP_BOTH

function ENT:SetupDataTables()
    self:NetworkVar("Float",  0, "MoveSpeed")
    self:NetworkVar("Float",  1, "BellyFullness")
    self:NetworkVar("Float",  2, "GrabStartTime")
    self:NetworkVar("Float",  3, "GrabDuration")
    self:NetworkVar("Float",  4, "PushBurstUntil")
    self:NetworkVar("Float",  5, "BiteAnimStart")
    self:NetworkVar("Float",  6, "FlinchEnd")
    self:NetworkVar("Int",    0, "GrabStruggle")
    self:NetworkVar("Int",    1, "GrabNeeded")
    self:NetworkVar("Bool",   0, "IsChasing")
    self:NetworkVar("Bool",   1, "IsFemale")
    self:NetworkVar("Entity", 0, "StomachEnt")
    self:NetworkVar("Entity", 1, "GrabbedPlayer")
end
