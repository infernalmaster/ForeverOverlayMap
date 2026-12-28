# Development notes

What was built, how it works, and the problems solved on the way, up to version 0.7.14 (December 2026). All in-game observations are from client 1.60.1.

Three kinds of evidence are kept apart here: **in game** means seen or measured in the real client, **stand-in** means the offline test described below, and **counted** means calculated from the data.

## How it works

### Maps

The maps are made from the game's geometry, not from its painted map pictures: filtered pictures looked poor. Each map is split into layers (roads, water, houses, floors, steps, lava and so on), each with a *line* and a *fill* picture.

- The pictures are white; the game colours them. A style is therefore only numbers, and changing a colour needs no new files.
- A line tile is 256 x 256 with a one-texel rim, a fill tile 128 x 128. A tile covers 254 texels of its level.
- Levels, in texels a yard: 2, 1, .5, .25 and .125 for the open world; 4, 2, 1 and .5 for roofed cities and dungeons.
- Each continent is one map. A row of tiles is stored as a string, one digit a tile: `0` nothing, `1` has a picture, `2` completely full (no file needed).
- The addon holds about 83,000 files, nearly all of them tiles. Empty space costs almost nothing on disk.

### Flat and tilted drawing

A flat, north-up map hangs on one frame, and only that frame moves. A tilted map cannot do that: addons get no shaders and no perspective for textures, so each tile is a square whose four corners are moved with `SetVertexOffset`. A picture on a pulled square is only straight if the square is small, so tiles near the camera are cut into quarters and sixteenths.

### Finding the camera (`Camera.lua`)

No game function tells an addon where the camera looks. The game does draw its waypoint marker over the world, though. The addon puts the waypoint in a known place, reads where the marker appears on the screen, and solves for heading and pitch with Newton's method.

- One sighting can have two answers. A surprising one is only believed after the marker is moved and seen where that answer predicts.
- Every waypoint move is announced to all addons that listen, so the marker is left alone while it is well in view.
- The player's own waypoint or followed quest is saved and restored.

### Finding the character in a dungeon (`Locate.lua`)

`UnitPosition` gives nothing inside instances. The game still shows a marker for a followed flight master, even one far outside. The addon follows several in turn, unseen, and fits position, height and camera angles to where the markers appear: least squares to start, then a filter that tracks movement. The storey is chosen from the calculated height.

### The waypoint and the tracked quest (`Goals.lua`)

`C_Map.GetUserWaypoint` and `C_SuperTrack` tell what the player follows, `C_QuestLog.GetQuestsOnMap` where a quest is, `C_Map.GetWorldPosFromMapPos` turns that into world yards.

- For an unfinished quest the game gives the place of its *work*, not of the character who takes it. So it is marked as on the game's own map (disc and dots), not with a grey question mark.
- The zone's map is asked first, then the maps it is part of, then `GetNextWaypoint`, the next step of the way.
- While the camera is measured the waypoint in the game is the addon's own. `Camera.Own()` tells what the player had chosen. For the same reason the events of waypoints are not used: it is looked twice a second.
- Out of view a goal stands on an ellipse, where the straight way to it leaves. A straight line on the ground is straight on the screen too, so this also holds for a tilted map and for places behind the camera.
- Their opacity is that of the frame they are in (`goalAlpha`), at first .2 more than that of the icons.

## Problems and solutions

### Picture formats

| Tried | Result in game |
| --- | --- |
| PNG, RGBA 8 bit | works |
| PNG, 8-bit palette | works; this is what ships |
| PNG, 4-bit palette | a green square |
| PNG, grey + alpha | not read; shows leftovers of other textures |

**Do not run a PNG optimiser that may lower the bit depth or change the colour type.** Eight shades of alpha look the same as sixteen at the strengths used. Together with the palette this made the tiles less than half as large.

New picture files are only seen after a full restart of the game. Changes to existing Lua files need only `/reload`.

### Alpha set twice

A texture's `SetAlpha` and the alpha of `SetVertexColor` are one number: the last call wins. This made the ground of the tilted map white in 0.4.x. Alpha and colour are now always set together in one place.

### CPU use of the tilted map

`/fom cpu` was added to see where the time goes. The number of squares was the main cost (about 3 microseconds each), not the waypoint marker.

| Version | Change | Tilted drawing, in game | Whole addon, in game |
| --- | --- | --- | --- |
| 0.7.4 | baseline, 1228 squares | 10.3 % | 12.5 % |
| 0.7.5 | empty parts of tiles are skipped (`Masks.lua`) | 7.2 to 8.4 % | |
| 0.7.6 | larger pieces near the camera, lighter arithmetic | 4.5 % | 6.7 % |

These were taken at zoom 3. Zoomed far out it costs more: 10.3 % for the whole addon at zoom .2 in 0.7.6.

Later steps:

- 0.7.8: tiles twice as large for a tilted map, with *Finer tiles* to go back; at rest the addon looks only five times a second.
- 0.7.9: a tilted map is laid out again only when it would otherwise be a pixel off. On the stand-in, walking with a still camera at zoom 2.4 needs about 20 updates a second.
- 0.7.9: a flat map that turns with the character had been laid out 59 times a second (4.5 %, in game). Now it is moved whole while walking and laid out again only for turns.

Considered and dropped:

- **Merging four tiles into one file:** two to three times the memory and no smaller package.
- **Coarser tiles in the distance:** only 5 to 19 % fewer squares (counted), with visible seams.
- **Cutting near tiles into halves instead of quarters:** the same number of squares for the same straightness.
- **All layers in one picture:** switching off every fill halved the squares (381 to 177) but the time only fell from 4.0 to 3.1 %, so it was not worth losing separate colours.

### Trembling names and icons

On the flat map, names and icons shook while walking. It took two attempts:

1. **0.7.10:** each label was being rounded to a pixel on its own, so they jumped at different moments. They now hang on one shared frame that moves by whole pixels. Icons became calmer; names still shook.
2. **0.7.11:** the game draws letters on whole pixels, so a map moving by fractions slides under them. The map itself now moves by whole pixels too. Names also sit a quarter of a pixel off, so that the edge of a name with an odd width does not fall exactly between two pixels. Confirmed good in game.

On a tilted map, names still move one pixel at a time.

### Smaller problems

- **The map ended in a straight line at sea.** The sea now fades out softly beyond the edge of the data (`Art/sea.png`).
- **Ironforge's water looked like lava.** All liquids under a roof shared one layer. Lava, water and slime are now separate, with the type read from the game's files. Liquid type 15 means "look at each square", so it is read from there.
- **Too many icons in the open world.** Outside cities only flight masters and innkeepers are shown by default.
- **Coloured icons without copies.** Since 0.7.13 the coloured icons are drawn from the client: `C_Texture.GetAtlasInfo` gives the file and its corners, and only the part that is not empty is used, so they fill the same square as before. If the client lacks one, our outline is shown. Zeppelin and tram have no fitting picture in the interface atlases, so they are always outlines.
- **Continents are too wide for exact numbers.** The canvas hangs from a point near the character instead of the map's corner.
- **Lua 5.1 allows 60 upvalues a function.** LuaJIT does not complain, so a file can pass there and still fail to load in the game. Test under real Lua 5.1 as well.
- **"45 KB of garbage a frame" was a false alarm.** It came from LuaJIT and the test itself. Under Lua 5.1 the addon leaves 3 to 7 KB a frame while the camera turns and under 1 KB while walking.

## Testing without the game

A stand-in for the game's functions runs the addon outside the client. It is strict: an unknown method, a missing picture or an invalid number is an error. It writes out what would be on the screen, and a second script draws that over a screenshot.

It can also visit every dungeon storey, tour the open world, run random actions and measure garbage. It cannot show how the real client rounds pixels or how much CPU it uses. Those always need the game.

The test is in `tests/`, the map-making scripts in `tools/` (see `tools/README.md` for the commands). The order in which the addon's own scripts run:

1. `overlay_tiles.py`: open world and roofed cities, icons, `Data.lua`
2. `overlay_dungeons.py`: dungeon storeys, `Dungeons.lua`
3. `liquids.mjs`, `overlay_liquids.py`: separate lava, water and slime
4. `overlay_pack.py`: pack the tiles
5. `overlay_masks.py`: `Masks.lua`; run it after every change to the tiles

## Before a release

- Load the addon under Lua 5.1 and run the offline tests.
- Regenerate `Masks.lua` if any tile changed.
- Raise the version in `ForeverOverlayMap.toc`.
- Say whether the update needs a restart (new pictures) or only `/reload`.
- Push an annotated tag, for example `git tag -a v0.7.13` and `git push origin v0.7.13`. GitHub Actions checks the version and the Lua files, packs `ForeverOverlayMap.zip` and, with `tools/update_zip.sh`, the files changed since the version before, and makes the release; the tag's message becomes its text. The same zip and text then go to CurseForge, for the game versions of the `.toc`'s `## Interface`. If only that part fails, use "Re-run failed jobs"; the secret `CF_API_TOKEN` is a token from the author's settings on CurseForge.

## Open points

- Whether the calculated place is right in real dungeons has not been confirmed in game.
- `/fom cpu` has not been measured in game since 0.7.9.
- 0.7.13 was played outside dungeons and looked right. 0.7.14 has only passed the offline tests: whether `GetQuestsOnMap` answers before the world map was opened once, and the numbers of the professions, have to be seen in game.
- Lava in the open world is still in the water layer.
- Licensing of the borrowed places. Bosses, doors, lifts and portals come mostly from GPL-3.0 projects, which is why this one is under GPL-3.0 too. For NPCs, QuestieDB says to treat content without a clear licence as "all rights reserved", while its team is fine with reuse under GPLv3; ask them before a public release.
