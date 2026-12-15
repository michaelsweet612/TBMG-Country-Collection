AddCSLuaFile()

-- The $50 Grenade. It goes off when it hits the ground and throws out a bunch more, which all go off too.
ENT.Type      = "anim"
ENT.Base      = "base_anim"
ENT.PrintName = "$50 Grenade"
ENT.Author    = "TbMg's Country Collection"
ENT.Spawnable = false

local FRONT = { { "TBMG COMPANY PRODUCT", 0.9 }, { "$50 GRENADE", 1.5 }, { "THROW AND THEN RUN", 1.0 } }
local BACK = {
    "WARNING: we are not responsible for",
    "anyone who gets injured with this",
    "product. Because you automatically",
    "agreed to the terms of service when",
    "it explodes. Enjoy your product.",
    "Before this one blows up, go to",
    "tbmgcompany.com to buy a new one.",
    "Only $536.",
}
ENT.LabelFront, ENT.LabelBack = FRONT, BACK
