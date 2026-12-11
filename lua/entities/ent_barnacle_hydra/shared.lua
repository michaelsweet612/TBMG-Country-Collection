AddCSLuaFile()

ENT.Type                  = "anim"
ENT.Base                  = "base_gmodentity"
ENT.PrintName             = "Hydra Plant Barnacle"
ENT.Author                = "TbMg's Country Collection"
ENT.Category              = "TbMg's Country Collection"
ENT.Spawnable             = false
ENT.AdminOnly             = false
ENT.AutomaticFrameAdvance = true
ENT.RenderGroup           = RENDERGROUP_BOTH

-- Hydra Head animation states (each of the 3 heads tracks its own state independently!):
-- 0=IDLE, 1=COIL, 2=LUNGE, 3=SWALLOW, 4=DIGEST_IDLE, 5=CHEWING, 6=SPIT_OUT, 7=DEAD, 8=RETRACT(Miss), 9=SPIT_ACID, 10=BURP
function ENT:SetupDataTables()
    self:NetworkVar("Int",    0, "BossHP")
    self:NetworkVar("Int",    1, "BossMaxHP")
    self:NetworkVar("Int",    2, "HeadState1")
    self:NetworkVar("Int",    3, "HeadState2")
    self:NetworkVar("Int",    4, "HeadState3")

    self:NetworkVar("Bool",   0, "BossDead")

    self:NetworkVar("Float",  0, "BellyFullness")
    self:NetworkVar("Float",  1, "PunchFlinchEnd")
    self:NetworkVar("Float",  2, "HeadYaw1")
    self:NetworkVar("Float",  3, "HeadYaw2")
    self:NetworkVar("Float",  4, "HeadYaw3")
    self:NetworkVar("Float",  5, "HeadStart1")
    self:NetworkVar("Float",  6, "HeadStart2")
    self:NetworkVar("Float",  7, "HeadStart3")
    self:NetworkVar("Float",  8, "HeadSwallow1")
    self:NetworkVar("Float",  9, "HeadSwallow2")
    self:NetworkVar("Float", 10, "HeadSwallow3")
    self:NetworkVar("Float", 11, "AcidWaveStart")

    self:NetworkVar("Vector", 0, "HeadStrike1")
    self:NetworkVar("Vector", 1, "HeadStrike2")
    self:NetworkVar("Vector", 2, "HeadStrike3")

    self:NetworkVar("Entity", 0, "StomachEnt")
end
