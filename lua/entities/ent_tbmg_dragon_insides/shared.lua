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
    Start   = Vector(24, 0, 1),
    Throat  = 98,                                                    -- walk past this and you are swallowed
    Drop    = Vector(24, 0, -268),
    ToGut   = 212,                                                   -- the far end of the stomach
}

-- the long way round (autorun/sh_tbmg_maze.lua): where the stomach drops you, and the light you pop out of
local function Cell(c) return TBMG_MAZE.Center(c.level, c.i, c.j) end
TBMG_INSIDES.MazeIn  = Cell(TBMG_MAZE.Start) + Vector(0, 0, 1)
TBMG_INSIDES.MazeOut = Cell(TBMG_MAZE.Exit)

function ENT:SetupDataTables()
    self:NetworkVar("Entity", 0, "Visitor")
    self:NetworkVar("Int",    0, "Ride")          -- 0 walking, 1 going down the throat, 2 into the gut
    self:NetworkVar("Float",  0, "RideStart")
end
