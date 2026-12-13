--[[===========================================================================
    TBMG DOT — the setting, the spawn menu section.
    What DOT does is in lua/autorun/server/sv_tbmg_dot.lua.
===========================================================================--]]

AddCSLuaFile()

CreateConVar("tbmg_dot_cleanup", "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED),
    "DOT trucks haul away destroyed vehicles (1 = on [default], 0 = off).", 0, 1)

CreateConVar("tbmg_dot_litter", "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED),
    "DOT crews clear away props players leave on the road (1 = on [default], 0 = off).", 0, 1)
CreateConVar("tbmg_dot_litter_wait", "12", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED),
    "Seconds a prop lies on the road before DOT is called (5-120).", 5, 120)
CreateConVar("tbmg_dot_drag_big", "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED),
    "The DOT heavy wrecker drags away big road props (1 = on [default], 0 = off).", 0, 1)
CreateConVar("tbmg_dot_drag_size", "90", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED),
    "A prop longer than this counts as big (60-400, 90 is about person height).", 60, 400)
CreateConVar("tbmg_dot_drag_wild", "0", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED),
    "Wild mode: the wrecker drags EVERY road prop through the city, glitching, then it vanishes (0 = off [default]).", 0, 1)

local CATEGORY = "TbMg's Country Collection"
local SECTION = "7. DOT"

local function Add(key, data)
    data.Category, data.SubCategory = CATEGORY, SECTION
    data.IconOverride = "entities/" .. key .. ".png"
    list.Set("NPC", key, data)
    if CLIENT then language.Add(key, data.Name) end
end

local function Truck(key, name, mode, variant)
    Add(key, { Name = name, Class = "ent_tbmg_dot_truck", KeyValues = { tbmg_dot_mode = mode, tbmg_dot_variant = variant } })
end

Truck("tbmg_dot_tow_truck", "DOT Tow Truck", "patrol", "tow_truck")
Truck("tbmg_dot_flatbed_ts", "DOT Flatbed (Intercontinental TerraKing)", "patrol", "flatbed_ts")
Truck("tbmg_dot_flatbed_mv", "DOT Flatbed (Intercontinental MW)", "patrol", "flatbed_mv")
Truck("tbmg_dot_heavy_wrecker", "DOT Heavy Wrecker", "patrol", "heavy_wrecker")
-- road closures: spawn them facing the way the traffic drives
local function Closure(key, name, side)
    Add(key, { Name = name, Class = "ent_tbmg_dot_truck",
               KeyValues = { tbmg_dot_mode = "closure", tbmg_dot_variant = "dot_truck", tbmg_dot_side = side } })
end

Closure("tbmg_dot_closure", "DOT Closure: Merge Left", "left")
Closure("tbmg_dot_closure_right", "DOT Closure: Merge Right", "right")
Closure("tbmg_dot_closure_both", "DOT Closure: Pass Both Sides", "both")
Closure("tbmg_dot_closure_block", "DOT Road Block: Road Closed", "block")
Add("tbmg_dot_cone", { Name = "DOT Traffic Cone", Class = "ent_tbmg_cone", Offset = 20 })
Add("tbmg_dot_worker", {
    Name = "DOT Worker", Class = "npc_citizen", Health = 100, KeyValues = { citizentype = "1" },
    SpawnFlags = 1048576,      -- doesn't tag along with players
    Model = { "models/humans/group01/male_02.mdl", "models/humans/group01/male_05.mdl",
              "models/humans/group01/male_08.mdl", "models/humans/group01/female_02.mdl" },
})
