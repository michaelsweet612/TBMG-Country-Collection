--[[===========================================================================
    TBMG Dedicated "Props" Spawnlist Category (Q -> Spawnlists -> Props)
    ---------------------------------------------------------------------------
    Adds a dedicated "Props" category with a custom tiny 16x16 logo
    (`icon16/tbmg_props.png`) featuring:
      • Milkymilk Carton (3D physics prop)
      • All Custom TBMG Map Doors & Gates turned into standalone physics props
      • TBMG Street, Map & Emergency Props
===========================================================================--]]

if not CLIENT then return end

local TBMG_PROPS_CONTENTS = {
    { type = "header", text = "Milkymilk" },
    { type = "model",  model = "models/tbmg/props/milkymilk.mdl" },

    { type = "header", text = "Custom Doors & Gates" },
    { type = "model",  model = "models/tbmg/props/vault_door.mdl" },
    { type = "model",  model = "models/tbmg/props/scp_blast_door.mdl" },
    { type = "model",  model = "models/tbmg/props/cell_door.mdl" },
    { type = "model",  model = "models/tbmg/props/mansion_gate.mdl" },
    { type = "model",  model = "models/tbmg/props/police_gate.mdl" },
    { type = "model",  model = "models/tbmg/props/sheriff_gate.mdl" },
    { type = "model",  model = "models/tbmg/props/curtain_panel.mdl" },
    { type = "model",  model = "models/tbmg/vehicles/amb_door_l.mdl" },
    { type = "model",  model = "models/tbmg/vehicles/amb_door_r.mdl" },

    { type = "header", text = "TBMG Street, Map & Emergency Props" },
    { type = "model",  model = "models/tbmg/props/gate_lever.mdl" },
    { type = "model",  model = "models/tbmg/props/signal.mdl" },
    { type = "model",  model = "models/tbmg/props/stopsign.mdl" },
    { type = "model",  model = "models/tbmg/props/stopsign_4way.mdl" },
    { type = "model",  model = "models/tbmg/props/yieldsign.mdl" },
    { type = "model",  model = "models/tbmg/vehicles/stretcher.mdl" },
    { type = "model",  model = "models/tbmg/vehicles/stretcher_low.mdl" },
    { type = "model",  model = "models/tbmg/vehicles/heart_monitor.mdl" },
    { type = "model",  model = "models/tbmg/vehicles/body_bag.mdl" },
    { type = "model",  model = "models/tbmg/vehicles/dot_board.mdl" },
}

hook.Add("PopulatePropMenu", "TBMG_AddPropsSpawnlist", function()
    if not spawnmenu or not spawnmenu.AddPropCategory then return end
    spawnmenu.AddPropCategory(
        "tbmg_props",
        "Props",
        TBMG_PROPS_CONTENTS,
        "icon16/tbmg_props.png",
        900,
        0
    )
end)
