AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "Hostile Furry"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

function ENT:SetupDataTables()
    self:NetworkVar("Float",  0, "MoveSpeed")
    self:NetworkVar("Float",  1, "JawOpen")
    self:NetworkVar("Float",  2, "BellyFullness")
    self:NetworkVar("Float",  3, "LungeUntil")
    self:NetworkVar("Float",  4, "PunchFlinchEnd")
    self:NetworkVar("Bool",   0, "IsChasing")
    self:NetworkVar("Entity", 0, "StomachEnt")
    self:NetworkVar("Entity", 1, "GrabbedPlayer")
    self:NetworkVar("Int",    0, "GrabStruggle")
    self:NetworkVar("Int",    1, "GrabNeeded")
end

-- Lock player movement while grabbed & shaken by a Hostile Furry (Click / E / Space to break free!)
hook.Add("StartCommand", "TBMG_HostileFurryGrabLock", function(ply, cmd)
    if not IsValid(ply) or not ply:Alive() then return end
    if not ply:GetNWBool("TBMG_FurryGrabbed", false) then return end
    cmd:ClearMovement()
    cmd:RemoveKey(IN_DUCK)
    cmd:RemoveKey(IN_SPEED)
end)
