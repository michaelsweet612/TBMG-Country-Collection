AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "Fire Baba Head (No Stem)"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

function ENT:SetupDataTables()
    -- States:
    -- 0 = Windup     (mouth facing sky, opens SUPER WIDE right before attacking!)
    -- 1 = AirLunge   (leaping through air with flat wide blanket mouth to catch target!)
    -- 2 = RollTwice  (on catch, rolls 2 full times across the floor before chewing!)
    -- 3 = UpsideChew (mouth facing SKY, chews VERY QUICKLY & INTENSELY, auto-spits at 16s!)
    -- 4 = SpitUp     (opens wide facing upward and launches victim out!)
    -- 5 = HopBack    (bounces back to its cut stem, mouth ALWAYS facing sky!)
    -- 6 = IdleHunt   (bouncing/waiting on its rear bump, mouth ALWAYS facing sky!)
    -- 7 = HopChase   (bouncing toward prey, mouth ALWAYS facing sky! 216u leash if stem-linked; unlimited if stemless!)
    -- 8 = Recover    (brief bounce recovery on floor, mouth facing sky)
    -- 9 = Dead
    self:NetworkVar("Int",    0, "HeadState")
    self:NetworkVar("Int",    1, "StruggleCount")
    self:NetworkVar("Int",    2, "StruggleNeeded")
    self:NetworkVar("Int",    3, "LastBumpZone")
    self:NetworkVar("Int",    4, "BumpSeq")
    self:NetworkVar("Float",  0, "StateStart")
    self:NetworkVar("Float",  1, "AimYaw")
    self:NetworkVar("Float",  2, "LastBumpTime")
    self:NetworkVar("Float",  3, "FlinchEnd")
    self:NetworkVar("Entity", 0, "TrappedVictim")
    self:NetworkVar("Entity", 1, "ParentStem")
end
