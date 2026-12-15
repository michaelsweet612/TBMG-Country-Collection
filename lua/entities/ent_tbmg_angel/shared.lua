--[[===========================================================================
    Angel — Friendly Blue Wolf Companion & MCPD K-9 Partner (`ent_tbmg_angel`)
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (SubCategory: "6. Furries").
    High-detail sculpted 3D blue wolf matching the reference art:
      • Vibrant turquoise-cyan fur + swept bright-cyan hair tuft
      • Concave pointed wolf ears fading into darker royal-blue/navy tips
      • Crisp white facial eye-mask, pointed cheek fur tufts & fluffy chest mane
      • Sculpted royal-blue rounded-rectangle glasses with translucent lenses
      • Big luminous sky-blue wolf eyes with natural blinking & head look-at
      • Organic bipedal walking + rotary quadruped galloping + turn lean
      • MCPD tactical vest & thigh gun holster on duty
      • Auto-equip real c_hands `headrubs` petting when pressing [E] on head!
===========================================================================--]]

AddCSLuaFile()

ENT.Type                  = "anim"
ENT.Base                  = "base_anim"
ENT.PrintName             = "Angel"
ENT.Author                = "TbMg's Country Collection"
ENT.Category              = "TbMg's Country Collection"
ENT.Spawnable             = false
ENT.AdminOnly             = false
ENT.RenderGroup           = RENDERGROUP_BOTH

function ENT:SetupDataTables()
    self:NetworkVar("Float",  0, "MoveSpeed")
    self:NetworkVar("Float",  1, "Hunger")          -- 0 = full, 100 = starving!
    self:NetworkVar("Float",  2, "BellyFullness")   -- 0..1.35 when digesting/carrying suspect or prey
    self:NetworkVar("Float",  3, "PatUntil")        -- Active head-rub timestamp
    self:NetworkVar("Float",  4, "HappyUntil")      -- Tail-wagging happy boost timestamp
    self:NetworkVar("Float",  5, "HopStart")        -- Playful hop / startled jump timestamp
    self:NetworkVar("Float",  6, "StruggleUntil")   -- Suspect punching/kicking inside belly!
    self:NetworkVar("Float",  7, "TurnRate")        -- Signed yaw angular velocity (deg/s) for smooth banking!
    self:NetworkVar("Float",  8, "HeadTilt")        -- Curious idle head-tilt angle (deg)
    self:NetworkVar("Float",  9, "PattingOwnerUntil") -- Angel gently patting owner on the head inside another stomach!
    self:NetworkVar("Bool",   0, "IsQuadruped")     -- false = walks on 2 legs, true = sprints on all fours!
    self:NetworkVar("Bool",   1, "MCPDMode")        -- true = wearing MCPD vest + thigh holster!
    self:NetworkVar("Bool",   2, "IsSitting")
    self:NetworkVar("Bool",   3, "HoldingGrenade")  -- true = caught a live grenade in his mouth!
    self:NetworkVar("Bool",   4, "HoldingProp")     -- true = carrying a caught fetch prop in his mouth!
    self:NetworkVar("Bool",   5, "AskingGoodJob")   -- true = just subdued suspect, asking "Did I do a good job?"
    self:NetworkVar("Bool",   6, "IsFollowing")     -- false on spawn; press [E] on Angel to toggle Follow / Wait!
    self:NetworkVar("Bool",   7, "IsPoliceVariant") -- true = dedicated Police Angel (MCPD K-9) variant!
    self:NetworkVar("Entity", 0, "OwnerPlayer")
    self:NetworkVar("Entity", 1, "StomachEnt")
    self:NetworkVar("Entity", 2, "LookTarget")      -- Entity Angel is naturally looking at!
    self:NetworkVar("String", 0, "HeldPropModel")
end
