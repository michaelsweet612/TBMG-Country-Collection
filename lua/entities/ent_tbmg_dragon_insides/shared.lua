AddCSLuaFile()

-- The inside of Juniper, big enough to walk round once her potion has shrunk you:
-- her mouth, down her throat into a stomach full of food, along her insides, and
-- then you simply pop back out beside her. One per visitor, built high in the sky.
ENT.Type        = "anim"
ENT.Base        = "base_anim"
ENT.PrintName   = "Juniper's Insides"
ENT.Spawnable   = false
ENT.RenderGroup = RENDERGROUP_OPAQUE

-- every room in the entity's own space; the server walls them in, the client paints them
TBMG_INSIDES = {
    TINY    = 0.2,                                                   -- visitors are this size
    Mouth   = { mins = Vector(0, -36, 0),    maxs = Vector(112, 36, 46) },
    Stomach = { mins = Vector(0, -95, -270), maxs = Vector(230, 95, -150) },
    Gut     = { mins = Vector(0, -16, -520), maxs = Vector(160, 144, -486) },
    Block   = { mins = Vector(0, 16, -520),  maxs = Vector(128, 112, -486) },   -- the middle the gut bends round
    Start   = Vector(24, 0, 1),
    Throat  = 98,                                                    -- walk past this and you are swallowed
    Drop    = Vector(24, 0, -268),
    ToGut   = 212,                                                   -- the far end of the stomach
    GutIn   = Vector(12, 0, -518),
    GutEnd  = Vector(14, 128, -518),                                 -- the light you pop out of
}

function ENT:SetupDataTables()
    self:NetworkVar("Entity", 0, "Visitor")
    self:NetworkVar("Int",    0, "Ride")          -- 0 walking, 1 going down the throat, 2 into the gut
    self:NetworkVar("Float",  0, "RideStart")
end
