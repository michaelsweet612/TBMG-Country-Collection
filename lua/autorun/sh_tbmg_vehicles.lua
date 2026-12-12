--[[===========================================================================
    TBMG Vehicles Tab Registration (Q -> Vehicles -> TbMg's Country Collection)
    ---------------------------------------------------------------------------
    Makes EVERY TBMG Civilian, Emergency, & MCPD vehicle spawnable directly
    from Garry's Mod's official Vehicles tab — parked, ready to hop in via [E],
    with full 3D cockpit interiors, 1st/3rd-person toggle ([Ctrl] or [V]),
    and smooth player driving physics!
===========================================================================--]]

TBMG_VEHICLES = TBMG_VEHICLES or {}

local VEHICLE_CATALOG = {
    -- Civilian & Commercial Vehicles
    { key = "tbmg_veh_civilian_car",        name = "Civilian Sedan",              icon = "entities/tbmg_civilian_car.png" },
    { key = "tbmg_veh_civilian_van",        name = "Civilian Cargo Van",          icon = "entities/tbmg_civilian_van.png" },
    { key = "tbmg_veh_truck_driver",        name = "Semi-Truck & Trailer",        icon = "entities/tbmg_truck_driver.png" },
    { key = "tbmg_veh_suspect_car",         name = "Fugitive Getaway Car",        icon = "entities/tbmg_fleeing_chase.png" },

    -- Emergency Services (EMS, Fire, & Coroner)
    { key = "tbmg_veh_ambulance",           name = "EMS Ambulance",               icon = "entities/tbmg_ems_ambulance.png" },
    { key = "tbmg_veh_firetruck",           name = "Fire Truck (Engine 01)",      icon = "entities/tbmg_fire_truck.png" },
    { key = "tbmg_veh_coroner_van",         name = "The Coroner (MCPD Van)",      icon = "entities/tbmg_coroner_van.png" },

    -- MCPD Police Fleet
    { key = "tbmg_veh_mcpd_cruiser",        name = "MCPD Patrol Cruiser",         icon = "entities/tbmg_mcpd_patrol_cruiser.png" },
    { key = "tbmg_veh_mcpd_crown_vic",      name = "MCPD Crown Vic",              icon = "entities/tbmg_mcpd_crown_vic.png" },
    { key = "tbmg_veh_mcpd_explorer",       name = "MCPD Foot Explorer SUV",      icon = "entities/tbmg_mcpd_foot_explorer.png" },
    { key = "tbmg_veh_mcpd_interceptor",    name = "MCPD Street Interceptor",     icon = "entities/tbmg_mcpd_interceptor.png" },
    { key = "tbmg_veh_mcpd_pink_interceptor", name = "MCPD Pink Interceptor",     icon = "entities/tbmg_mcpd_pink_interceptor.png" },
    { key = "tbmg_veh_mcpd_parking",        name = "MCPD Parking Enforcement",    icon = "entities/tbmg_mcpd_parking_car.png" },
    { key = "tbmg_veh_mcpd_police_van",     name = "MCPD Police Transport Van",   icon = "entities/tbmg_mcpd_police_van.png" },
    { key = "tbmg_veh_mcpd_swat_van",       name = "MCPD SWAT BearCat Van",       icon = "entities/tbmg_mcpd_swat_van.png" },
    { key = "tbmg_veh_mcpd_apc",            name = "MCPD Armored APC",            icon = "entities/tbmg_mcpd_apc.png" },
    { key = "tbmg_veh_mcpd_semi",           name = "MCPD Police Semi Truck",      icon = "entities/tbmg_mcpd_semi.png" },
}

TBMG_VEHICLES.Catalog = VEHICLE_CATALOG

for _, v in ipairs(VEHICLE_CATALOG) do
    list.Set("Vehicles", v.key, {
        Name         = v.name,
        Class        = "prop_vehicle_prisoner_pod",
        Category     = "TbMg's Country Collection",
        Author       = "TbMg's Country Collection",
        Information  = "Press [E] to drive • W/A/S/D steer • [SPACE] handbrake • [SHIFT] boost • [CTRL] or [V] 1st/3rd person • [R] siren/horn",
        Model        = "models/buggy.mdl",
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
