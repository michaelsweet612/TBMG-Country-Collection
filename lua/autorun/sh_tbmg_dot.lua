--[[===========================================================================
    TBMG DOT — the setting, the spawn menu section and the workers' hi-vis vest.
    What DOT does is in lua/autorun/server/sv_tbmg_dot.lua.
===========================================================================--]]

AddCSLuaFile()

CreateConVar("tbmg_dot_cleanup", "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED),
    "DOT trucks haul away destroyed vehicles (1 = on [default], 0 = off).", 0, 1)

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
Truck("tbmg_dot_heavy_wrecker", "DOT Heavy Wrecker", "patrol", "heavy_wrecker")
Truck("tbmg_dot_closure", "DOT Road Closure (face with traffic)", "closure", "dot_truck")
Add("tbmg_dot_cone", { Name = "DOT Traffic Cone", Class = "ent_tbmg_cone", Offset = 20 })
Add("tbmg_dot_worker", {
    Name = "DOT Worker", Class = "npc_citizen", Health = 100, KeyValues = { citizentype = "1" },
    Model = { "models/humans/group01/male_02.mdl", "models/humans/group01/male_05.mdl",
              "models/humans/group01/male_08.mdl", "models/humans/group01/female_02.mdl" },
})

if SERVER then return end

local ORANGE, STRIPE = Color(255, 122, 10), Color(228, 240, 90)

local function DrawVest(self)
    self:DrawModel()
    local bone = self:LookupBone("ValveBiped.Bip01_Spine2")
    if not bone then return end
    local pos, ang = self:GetBonePosition(bone)
    if not pos then return end
    -- in this bone's space +x runs up the spine and +y out of the chest
    render.SetColorMaterial()
    render.DrawBox(pos, ang, Vector(-10, -4.6, -7.6), Vector(6, 6.4, 7.6), ORANGE)
    render.DrawBox(pos, ang, Vector(-6.4, -4.8, -7.8), Vector(-4.4, 6.6, 7.8), STRIPE)
end

timer.Create("TBMG_DOT_Vests", 1, 0, function()
    for _, npc in ipairs(ents.FindByClass("npc_citizen")) do
        if not npc.TBMG_Vest and npc:GetNWBool("TBMG_DOTWorker", false) then
            npc.TBMG_Vest = true
            npc.RenderOverride = DrawVest
        end
    end
end)
