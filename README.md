# Forever Overlay Map

A see-through map drawn right over the game, with you in the middle. An addon for **World of Warcraft: Forever**.

Both continents, Zephras Isle, all six capital cities, dungeons, raids and battlegrounds, storey by storey. You see where you are going without opening a map.

**[Download on CurseForge](https://www.curseforge.com/wow/addons/forever-overlay-map)**

https://github.com/user-attachments/assets/4325792f-9fff-4500-b305-6798380b6061


| | |
| --- | --- |
| ![The map in Ironforge, by the Great Forge](docs/images/1-city.jpeg) | ![The map in Ironforge, above the lava](docs/images/2-lava.jpeg) |
| ![The map in the snow at the Gates of Ironforge](docs/images/3-snow.jpeg) | ![The map in a stone hall of Ironforge](docs/images/4-stone-hall.jpeg) |

## Features

- **Three ways to lie:** flat, at a fixed tilt, or *by camera*, where the map lies on the ground and follows your view.
- **North up or turning with you**, for the flat and tilted map.
- **Dungeons, raids and battlegrounds:** 59 instances, a separate map for each storey.
- **Icons:** flight masters, innkeepers, banks, mailboxes, trainers, vendors, bosses, portals and more. Each kind can be switched off; coloured or outlined.
- **Your waypoint and the tracked quest** on the map, or at its edge with a pointer when they are out of view. A finished quest is a yellow question mark where you hand it in; an unfinished one is a disc with three dots where its work is. They have an opacity of their own.
- **Your own trainers:** only those of your class and of the professions you have learned. One check in the settings shows all of them, weapon masters and riding trainers too.
- **Ten ready styles**, or your own: colour, line and fill of every layer, opacity, zoom, map size.
- **Separate settings** for outdoors and under a roof.

![Both continents](docs/images/continents.jpg)

## Install

The easiest way is to install it from [CurseForge](https://www.curseforge.com/wow/addons/forever-overlay-map).

To install it by hand, download `ForeverOverlayMap.zip` from [Releases](https://github.com/infernalmaster/ForeverOverlayMap/releases) and unpack it, or take the `ForeverOverlayMap` folder of this repository.

1. Quit the game.
2. If you have an older version, delete its `ForeverOverlayMap` folder. Your settings are kept elsewhere.
3. Put the `ForeverOverlayMap` folder into `_forever_/Interface/AddOns`.
4. Start the game. `/reload` is not enough: the game does not see new picture files until it is restarted.

A release also has a small `update-from-….zip` with only the changed files. If you have exactly the version in its name, unpack it over your `ForeverOverlayMap` folder, without deleting it.

Made for clients 1.60.1 and 1.60.2 (interface 16001 and 16002). Unpacked, the addon takes about 330 MB on the disk.

## Use

Click the minimap icon to show or hide the map, right-click it for the settings, drag it to move it.

| Command | What it does |
| --- | --- |
| `/fom` | open or close the settings |
| `/fom show`, `/fom hide` | show or hide the map |
| `/fom +`, `/fom -` | zoom in or out |
| `/fom style` | next ready style |
| `/fom flat`, `/fom fixed`, `/fom camera` | how the map lies |
| `/fom turn` | turn with the character, or north up |
| `/fom cpu` | measure ten seconds of play and print what each part of the addon costs |

The show/hide key can be chosen in the settings window. All keys are under **Options > Keybindings > Forever Overlay Map**.

![The settings window](docs/images/settings.jpg)

## Good to know

- **A tilted map costs CPU.** It has to be laid out again many times a second. A flat map that keeps north up costs the least. To make a tilted one cheaper, zoom in, lower *Updates a second*, or leave *Finer tiles* off.
- **By camera** and **dungeons** borrow the game's waypoint for moments at a time, because the game tells addons neither the camera's angles nor your place in a dungeon. Your own waypoint or followed quest is given back.
- **In a dungeon** the place is calculated, not given by the game. It needs a view ahead: with the camera pointing steeply down, the last known place stays.
- **The waypoint and the quest** are not shown in dungeons, nor when they are on another continent.
- Lava in the open world is still coloured as water. In cities and dungeons, lava, water and slime are separate layers.

## Files

| File | Contents |
| --- | --- |
| `Map.lua` | drawing: tiles, tilt, names, icons, the main loop |
| `Camera.lua` | finds the camera's heading and pitch |
| `Locate.lua` | finds the character inside dungeons |
| `Goals.lua` | the waypoint, the tracked quest, whose trainers are shown |
| `Styles.lua` | layers, ready styles, saved settings |
| `Options.lua` | settings window and slash commands |
| `Button.lua` | minimap icon |
| `Tiles/`, `Data.lua`, `Dungeons.lua`, `Masks.lua` | the maps, made by scripts |
| `Art/` | icons, the arrow, soft edges |

How it works, what was tried and which problems were solved: [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md). The scripts that make the maps: [tools/README.md](tools/README.md). How to release: [docs/RELEASING.md](docs/RELEASING.md).

## Credits

- Camera constants measured by Starfall Trail (PxPerfectMike, MIT).
- The idea of finding your place in a dungeon from on-screen markers: Dungeon Maps Navigation, MapUtils and One for All. The code here is our own.
- Places of NPCs and mailboxes: [QuestieDB](https://github.com/Questie/QuestieDB).
- Places of bosses, dungeon doors, lifts and portals, by way of Twinmap Forever: One for All (Smoergi, GPL-3.0-or-later), Forever Simple World Map (Tarolg, MIT), [Forever Dungeon Routes](https://github.com/Checkov23/ForeverDungeonRoutes) (Checkov23, MIT; its newest data GPL-3.0-or-later), MapUtils (D4KiR, GPL-3.0), [CMaNGOS](https://github.com/cmangos) classic-db (GPL-3.0) and [Shortest Path Forever](https://github.com/cjber/shortest-path-forever) (GPL-3.0-or-later).
- The map files were made with the help of the game-file readers of [Twinmap Forever](https://github.com/catubba/twinmap-forever) (GPL-3.0; not included here).

The notices of these projects: [THIRD-PARTY-LICENSES](THIRD-PARTY-LICENSES).

## License

Copyright (C) 2026 Rostyslav Diachok

The addon, its map drawings and the scripts are free software under the [GNU General Public License, version 3](LICENSE). They come without any warranty.

The licence does not cover what belongs to others: the game itself and the screenshots. The coloured icons are the game's own, shown from the client; no copies are included. Places of NPCs, bosses and transport come from the projects named above and stay under their terms.

World of Warcraft and its map data belong to Blizzard Entertainment. This addon is not affiliated with or endorsed by Blizzard.
