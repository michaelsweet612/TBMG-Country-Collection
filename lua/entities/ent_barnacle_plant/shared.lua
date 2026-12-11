AddCSLuaFile()

ENT.Type                  = "anim"
ENT.Base                  = "base_gmodentity"
ENT.PrintName             = "Plant Barnacle"
ENT.Author                = "TbMg's Country Collection"
ENT.Category              = "TbMg's Country Collection"
ENT.Spawnable             = false
ENT.AdminOnly             = false
ENT.AutomaticFrameAdvance = true
ENT.RenderGroup           = RENDERGROUP_BOTH

-- Plant Barnacle animation states:
-- 0=IDLE, 1=COIL, 2=LUNGE, 3=SWALLOW, 4=DIGEST_IDLE, 5=CHEWING, 6=SPIT_OUT, 7=DEAD, 8=RETRACT(Miss), 9=SPIT_ACID, 10=BURP
function ENT:SetupDataTables()
    self:NetworkVar("Int",    0, "PlantState")
    self:NetworkVar("Float",  0, "StateStart")
    self:NetworkVar("Float",  1, "AimYaw")
    self:NetworkVar("Float",  2, "SwallowProgress")
    self:NetworkVar("Float",  3, "PunchFlinchEnd")
    self:NetworkVar("Float",  4, "BellyFullness")
    self:NetworkVar("Vector", 0, "StrikeTargetPos")
    self:NetworkVar("Entity", 0, "StomachEnt")
end
