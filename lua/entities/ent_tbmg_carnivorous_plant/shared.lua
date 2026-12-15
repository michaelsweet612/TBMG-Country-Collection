AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "Carnivorous Plant"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_OPAQUE

function ENT:SetupDataTables()
    -- 0 = open on the ground, 1 = trembling (the warning), 2 = snapping shut,
    -- 3 = holding a victim, 4 = opening again, 5 = shut on nothing, 6 = dead
    self:NetworkVar("Int",    0, "TrapState")
    self:NetworkVar("Int",    1, "StruggleCount")
    self:NetworkVar("Int",    2, "BumpSeq")
    self:NetworkVar("Float",  0, "StateStart")
    self:NetworkVar("Float",  1, "AimYaw")          -- where the trapped player's camera sits
    self:NetworkVar("Float",  2, "LastBumpTime")
    self:NetworkVar("Entity", 0, "TrappedVictim")
end

-- A trapped victim uses the Venus Flytrap's own "held in a plant's mouth" flags
-- (TBMG_VenusTrapped / TBMG_VenusTrapEnt), so the movement lock, the punching keys,
-- the hidden hands, the camera and every other creature's "already taken" check apply.
