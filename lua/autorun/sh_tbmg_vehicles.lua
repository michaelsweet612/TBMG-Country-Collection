--[[===========================================================================
    TBMG Vehicles Tab Registration (Q -> Vehicles -> TbMg's Country Collection)
    ---------------------------------------------------------------------------
    Makes EVERY TBMG Civilian, Emergency, & MCPD vehicle spawnable directly
    from Garry's Mod's official Vehicles tab — parked, ready to hop in via [E],
    with full 3D cockpit interiors, 1st/3rd-person toggle ([Ctrl] or [V]),
    and smooth player driving physics!
===========================================================================--]]

if SERVER then AddCSLuaFile() end

TBMG_VEHICLES = TBMG_VEHICLES or {}

local VEHICLE_CATALOG = {
    -- Civilian & Commercial Vehicles
    { key = "tbmg_veh_civilian_car", model = "civilian",        name = "Civilian Sedan",              icon = "entities/tbmg_civilian_car.png" },
    { key = "tbmg_veh_crown_civ", model = "crown_civ",           name = "Focus Crown Victoria",         icon = "entities/tbmg_crown_civ.png" },
    { key = "tbmg_veh_charger", model = "charger_civ",             name = "Duke Stallion",               icon = "entities/tbmg_charger_civ.png" },
    { key = "tbmg_veh_f150", model = "f150",                name = "Focus A-250",                  icon = "entities/tbmg_f150.png" },
    { key = "tbmg_veh_rancher", model = "rancher",             name = "TbMg Rancher 1500",           icon = "entities/tbmg_rancher.png" },
    { key = "tbmg_veh_civilian_van", model = "van",        name = "Civilian Cargo Van",          icon = "entities/tbmg_civilian_van.png" },
    { key = "tbmg_veh_armored_truck", model = "armored_truck", name = "Armored Truck (Non-Commercial)",        icon = "entities/tbmg_armored_truck.png" },
    { key = "tbmg_veh_armored_tbmg", model = "armored_tbmg", name = "TBMG Bank Truck (Commercial)",        icon = "entities/tbmg_armored_tbmg.png" },
    { key = "tbmg_veh_armored_blinks", model = "armored_blinks", name = "Blink's Truck (Commercial)",        icon = "entities/tbmg_armored_blinks.png" },
    { key = "tbmg_veh_armored_lumis", model = "armored_lumis", name = "Lumis Truck (Commercial)",        icon = "entities/tbmg_armored_lumis.png" },
    { key = "tbmg_veh_truck_driver", model = "semi_civ",        name = "Semi-Truck & Trailer",        icon = "entities/tbmg_truck_driver.png" },
    { key = "tbmg_veh_tanker", model = "semi_civ",              name = "Fuel Tanker Truck",           icon = "entities/tbmg_tanker.png" },
    { key = "tbmg_veh_taxi", model = "taxi",                    name = "TbMg Taxi (with driver)",     icon = "entities/tbmg_taxi.png",
      info = "Press [E] to get in the back • pick a spot on the map and the driver takes you there • [R] change destination" },
    { key = "tbmg_veh_suspect_car", model = "suspect",         name = "Fugitive Getaway Car",        icon = "entities/tbmg_fleeing_chase.png" },

    -- Emergency Services (EMS, Fire, & Coroner)
    { key = "tbmg_veh_ambulance", model = "ambulance",           name = "EMS Ambulance",               icon = "entities/tbmg_ems_ambulance.png" },
    { key = "tbmg_veh_firetruck", model = "fire_truck",           name = "Fire Truck (Engine 01)",      icon = "entities/tbmg_fire_truck.png" },
    { key = "tbmg_veh_coroner_van", model = "coroner_van",         name = "The Coroner (MCPD Van)",      icon = "entities/tbmg_coroner_van.png",
      info = "Homicide & Crime Scene Clean-up Unit • Press [E] to drive" },
    { key = "tbmg_veh_detective_car", model = "detective_car",     name = "Unmarked Detective Car",      icon = "entities/tbmg_detective_car.png" },

    -- DOT
    { key = "tbmg_veh_dot_tow", model = "tow_truck",             name = "DOT Tow Truck",               icon = "entities/tbmg_dot_tow_truck.png",
      info = "Press [E] to drive • back up to a car and Left click to load it, click again to unload" },
    { key = "tbmg_veh_dot_flatbed_ts", model = "flatbed_ts",     name = "DOT Flatbed (TerraKing)",     icon = "entities/tbmg_dot_flatbed_ts.png",
      info = "Press [E] to drive • back up to a car and Left click to load it, click again to unload" },
    { key = "tbmg_veh_dot_flatbed_mv", model = "flatbed_mv",     name = "DOT Flatbed (MW)",            icon = "entities/tbmg_dot_flatbed_mv.png",
      info = "Press [E] to drive • back up to a car and Left click to load it, click again to unload" },
    { key = "tbmg_veh_dot_heavy", model = "heavy_wrecker",       name = "DOT Heavy Wrecker",           icon = "entities/tbmg_dot_heavy_wrecker.png",
      info = "Press [E] to drive • Left click hooks the semi or big vehicle behind you, click again to unhook" },
    { key = "tbmg_veh_dot_truck", model = "dot_truck",           name = "DOT Arrow Board Truck",       icon = "entities/tbmg_dot_closure.png",
      info = "Press [E] to drive • Left click turns the lights and arrow board on and off" },

    -- MCPD Police Fleet
    { key = "tbmg_veh_mcpd_cruiser", model = "police",        name = "MCPD Police Crown Victoria",         icon = "entities/tbmg_mcpd_patrol_cruiser.png" },
    { key = "tbmg_veh_mcpd_crown_vic", model = "police",      name = "MCPD Crown Vic Interceptor",              icon = "entities/tbmg_mcpd_crown_vic.png" },
    { key = "tbmg_veh_mcpd_explorer", model = "foot_explorer",       name = "MCPD Foot Explorer SUV",      icon = "entities/tbmg_mcpd_foot_explorer.png" },
    { key = "tbmg_veh_mcpd_interceptor", model = "interceptor",    name = "MCPD Street Interceptor",     icon = "entities/tbmg_mcpd_interceptor.png" },
    { key = "tbmg_veh_mcpd_pink_interceptor", model = "pink_interceptor", name = "MCPD Pink Duke Stallion",     icon = "entities/tbmg_mcpd_pink_interceptor.png" },
    { key = "tbmg_veh_mcpd_parking", model = "parking_enforce",        name = "MCPD Parking Enforcement",    icon = "entities/tbmg_mcpd_parking_car.png" },
    { key = "tbmg_veh_mcpd_police_van", model = "police_van",     name = "MCPD Police Transport Van",   icon = "entities/tbmg_mcpd_police_van.png" },
    { key = "tbmg_veh_mcpd_swat_van", model = "swat_van",       name = "MCPD SWAT BearCat Van",       icon = "entities/tbmg_mcpd_swat_van.png" },
    { key = "tbmg_veh_mcpd_apc",            name = "MCPD Armored APC",            icon = "entities/tbmg_mcpd_apc.png" },
    { key = "tbmg_veh_mcpd_semi", model = "semi_police",           name = "MCPD Police Semi Truck",      icon = "entities/tbmg_mcpd_semi.png" },
}

TBMG_VEHICLES.Catalog = VEHICLE_CATALOG

for _, v in ipairs(VEHICLE_CATALOG) do
    list.Set("Vehicles", v.key, {
        Name         = v.name,
        Class        = "prop_vehicle_prisoner_pod",
        Category     = "TbMg's Country Collection",
        Author       = "TbMg's Country Collection",
        Information  = v.info or "Press [E] to drive • W/A/S/D steer • [SPACE] handbrake • [SHIFT] boost • [CTRL] or [V] 1st/3rd person • [R] siren/horn",
        Model        = v.model and ("models/tbmg/vehicles/" .. v.model .. ".mdl") or "models/combine_apc.mdl",
        IconOverride = v.icon,
        KeyValues    = {
            vehiclescript     = "scripts/vehicles/prisoner_pod.txt",
            tbmg_vehicle_type = v.key,
        },
    })
    if CLIENT then
        language.Add(v.key, v.name)
    end
end
