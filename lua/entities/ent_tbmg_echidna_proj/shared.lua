AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "Echidna Projectile"
ENT.Author      = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.RenderGroup = RENDERGROUP_TRANSLUCENT

-- ProjKind IDs:
--   1 = Lambda Slime Spit       (parabolic, Slimy slow)
--   2 = Worm Spit Rock          (parabolic boulder)
--   3 = Queen Harpy Feather     (destructible/shootable razor dagger!)
--   4 = Lamia Mage Magic Bolt   (fast cyan-violet missile)
--   5 = Lamia Mage Grab Orb     (homing pink-violet snare+reel spell!)
--   6 = Arachne Web Shot        (fast white-pink silk snare+reel shot!)
--   7 = Cybele Venom Glob       (magenta poison DoT down to 1 HP!)
--   8 = Dryad Mud Glob          (parabolic/ground wave, pulls inward + Slimy!)
--   9 = Undine Water Wave/Rain  (parabolic/ground wave, pulls inward + Slimy!)
--  10 = Delta Health Orb        (+15 HP glowing green pickup!)

function ENT:SetupDataTables()
    self:NetworkVar("Int",    0, "ProjKind")
    self:NetworkVar("Entity", 0, "ProjOwner")
end
