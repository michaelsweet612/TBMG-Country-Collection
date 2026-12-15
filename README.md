# TbMg's Country Collection

A big Garry's Mod addon that turns a normal map into a small country that keeps running by itself. There's a police force, traffic on the roads, civilians with their own business, gangs, ambulances, road crews, and a lot of creatures that want to eat you.

It started out as one NPC addon (that's why the folder is still called `npc_grigori_brother`) and just kept growing. I build it one idea at a time, so it's a bit of everything. Some parts are very polished and some are still rough, see the bottom of this page.

## Install

1. Download the zip from the Releases page, or clone this repo.
2. Put the folder in `garrysmod/addons/`. Keep the folder name as `npc_grigori_brother`.
3. Start the game. Everything shows up in the spawn menu under **TbMg's Country Collection**.

You only need Garry's Mod with Half-Life 2 mounted. It doesn't need any other addons, and it should be the only copy of the MCPD stuff you have installed. If you have an older standalone `mcpd_police` addon, delete it, they fight each other.

## Settings

Hold **C** and open **TBMG Settings**. Only the server owner (or the host in singleplayer) can change things there, and it all saves between sessions.

If you don't want creatures eating you, there's a switch for that too. It's in the context menu.

There's also a section called **Background systems**. These are the things the mod does on its own even when you haven't spawned anything, like ambient traffic, random wanted people, road crews, the bitcoin market and so on. Each one has its own switch, so if the game is running badly, turn things off until it gets better. Ambient traffic, parked car suspension, police radio chatter and the black figure director start turned off, so switch those on if you want them. There are also two buttons to flip all of them at once. From the console you can use `tbmg_background_off` and `tbmg_background_on`.

## What's in it

### MCPD (the police)

The main part. Officers patrol, answer calls, and react to what you do. You get wanted stars (up to 8) and the response grows with them: patrol cars, SWAT vans, a ballistic shield team, juggernauts, military soldiers, APCs and helicopters at the top.

- Officers use tasers, beanbag shotguns and handcuffs when they're trying to arrest you instead of kill you. SWAT will taser you and walk in to cuff you.
- There's a riot control line. They stand shoulder to shoulder behind clear MCPD shields, they won't shoot their own, and they open a little door for other officers to get through. Cars and civilians keep away from them.
- Prison, bail, bribes, a rap sheet that tracks what you actually did, and an iPad terminal you can carry around.
- Weapons: Glock, SWAT rifle (with a magnifier on right click twice), taser, beanbag shotgun, scanner, surrender and handcuffs.
- Closed captions for the mod's own guns, sounds and creatures.
- Armor. Spawn **Armor: Light**, **Medium**, **Medium II** or **Heavy** from the Entities tab and press E on it. They hold 100, 150, 200 and 300. You wear it (other people can see it on you) and a **SUIT 2** box shows up next to your normal SUIT. It takes 90% of every hit before your suit does, and when it's used up it breaks, falls off and the box goes away.

### Traffic and vehicles

Cars follow roads, stop at lights, pull over for sirens and queue behind each other. You can get in most of them with **E** and drive.

Civilian cars, vans, taxis, semi trucks and trailers, police cruisers, the SWAT van, ambulances, fire trucks, a coroner van, a detective car, DOT trucks with cones and the suspect getaway car. They have working suspension and damage.

### Civilians and the rest of the town

Witnesses who call the cops, hot dog vendors, gun dealers (sketchy ones), construction crews, gangs that actually fight each other, open carry, an ATM and a bitcoin market, billboards with a lot of ads, flagpoles, and a shop building.

Emergency services show up on their own: ambulance and paramedics who can revive people, firefighters, coroners and detectives.

### Creatures

- Barnacles: plant, sand and hydra versions, with a stomach you can punch your way out of.
- Venus flytrap, carnivorous plant, a stalk plant that lunges at you, and a platform plant that shakes when you stand on it.
- **Angel**, who follows you around and can also be an MCPD K-9.
- **Juniper**, a big dragon. Leave her alone and she's friendly. Hit her and she'll grab you, lick you, and swallow you. You can also ask for the tour, shrink down and walk through the inside, all the way from her mouth to the end of one very long intestine.
- Headcrabs, the furry, hot dog things, the Black Figure, the Missing Figure, the G-Man, and a few Zelda style monsters (likelike, deku like, fire baba).

## Known problems

- I test most things with scripts and by playing, but a lot of this has only been tried in singleplayer. Multiplayer might have problems I haven't seen.
- Lots of officers and gear at once can drop your framerate. The Background systems switches help.
- The big addons are big. The download is a couple hundred MB because of the models and sounds.
- Maps matter. Traffic works best on maps with real roads. On flat maps it falls back to a loop.

If something breaks, open an issue and say what you were doing right before it.

## Credits

Made by TbMg. Uses stock Half-Life 2 and Garry's Mod models and sounds as a base. The dragon, the police uniforms, the vehicles and most of the other models were made for this addon.
