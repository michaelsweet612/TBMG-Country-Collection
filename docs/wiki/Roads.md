# Roads

Cars find the map's roads by themselves. They read the map and look for anything that looks like a road: road, asphalt, street, highway, pavement, tarmac, cobble and so on. You don't have to set anything up.

Once they know a road:

- they keep to the **right** side and never drive into oncoming traffic
- they turn at random at junctions
- at junctions without lights, one car goes at a time
- at a narrow dead end they do a three point turn

This works on our [TbMg City](TbMg-City) maps and on other maps with real roads, like Big City Improved. On flat or odd maps it may not find anything.

## If the cars miss a road

Teach it to them by driving it.

1. Type `!road` in chat.
2. Drive along the road.
3. Type `!road` again to stop.

| Command | What it does |
|---|---|
| `!road show` | Show the roads the cars know |
| `!road undo` | Remove the last one you added |
| `!road clear yes` | Remove all of the ones you added |
| `!road find` | Search the map again |

There are buttons for these in [Settings](Settings) under **Roads**, and a console command, `tbmg_road`. In multiplayer only admins can use them. Saved roads go in `data/tbmg_roads/`, one file per map.

## Traffic lights

City junctions on our maps have working lights. A light stays green until a queue builds up the other way. Then it changes, going yellow and then all red first. Cars turning left take turns.

In Settings you can turn the lights off, use them on TbMg maps only, or try them on every map with roads.
