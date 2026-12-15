AddCSLuaFile()

-- Juniper, a big round dragon with wings. She is friendly: talk to her, or ask to be
-- shown around her insides. She only goes for somebody who has attacked her first.
ENT.Type        = "anim"
ENT.Base        = "base_anim"
ENT.PrintName   = "Juniper the Dragon"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_OPAQUE

-- what the closed captions call her, and how they word what happens inside her
ENT.CaptionName  = "Juniper"
ENT.CaptionColor = "110,230,210"
ENT.Captions = {
    splash = "[Splash into Juniper's tummy]",
    bubble = "[Juniper's tummy gurgling]",
    sizzle = "[Juniper's tummy bubbling]",
    chew   = "[Juniper's tummy churning around you]",
    digest = "[Juniper's belly rumbling]",
    gag    = "[Juniper hiccups]",
    spit   = "[Juniper hiccups you up into her throat]",
    final  = "[Juniper's belly goes quiet. You were digested]",
}

-- what she is doing
JUNIPER_IDLE, JUNIPER_CHASE, JUNIPER_HOLD, JUNIPER_GULP, JUNIPER_STOMP, JUNIPER_PIN = 0, 1, 2, 3, 4, 5
JUNIPER_SIT, JUNIPER_THROAT, JUNIPER_SPIT, JUNIPER_POTION, JUNIPER_TALK, JUNIPER_DOWN = 6, 7, 8, 9, 10, 11
JUNIPER_REGULP = 12                              -- too slow to get out of her throat: down again

-- where things are on her, standing (x forward, y left, z up)
-- (she towers: about three and a half people tall; these match autorun/sh_tbmg_juniper_rig.lua)
JUNIPER_HAND  = Vector(80, -20, 150)             -- her right hand, holding somebody
JUNIPER_MOUTH = Vector(74, -8, 180)              -- where they go out of sight
JUNIPER_NECK  = Vector(32, 0, 212)
JUNIPER_FOOT  = Vector(56, -48, 0)               -- under her right foot

function ENT:SetupDataTables()
    self:NetworkVar("Int",    0, "Act")
    self:NetworkVar("Int",    1, "StruggleCount")
    self:NetworkVar("Float",  0, "StateStart")
    self:NetworkVar("Float",  1, "AimYaw")          -- where a held player's camera sits
    self:NetworkVar("Float",  2, "LastBumpTime")
    self:NetworkVar("Float",  3, "LickAt")
    self:NetworkVar("Bool",   0, "Walking")
    self:NetworkVar("Entity", 0, "TrappedVictim")
end
