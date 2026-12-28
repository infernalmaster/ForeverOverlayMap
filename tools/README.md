# How the maps are made

Everything in `Tiles/`, `Art/`, `Data.lua`, `Dungeons.lua` and `Masks.lua` is made by these scripts. Nothing is drawn by hand; even the outline icons are paths in `icons.py`.

They only read the game, from `/Applications/World of Warcraft`, and never write to it.

## What you need

- the game installed, about 20 GB of free space for intermediate files
- Node.js with `--experimental-transform-types`, and [uv](https://docs.astral.sh/uv/), which fetches the Python packages by itself
- the game-file readers of Twinmap Forever (GPL-3.0, not copied here):

```sh
git clone https://github.com/catubba/twinmap-forever twinmap && git -C twinmap checkout 0961b8c1f511bf875f63aa195ffd897e80c53d4c
R=$PWD/twinmap/app
sed 's/^function copiesOf/export function copiesOf/' $R/src/main/props.ts > $R/src/main/props-peek.ts
awk '{print} NR==439{print "  ;(globalThis as any).__cluster = cluster"}' $R/src/main/walk.ts > $R/src/main/walk-peek.ts
```

- `QuestieDB_Forever.toc` with its data, from a [QuestieDB](https://github.com/Questie/QuestieDB) release (1.1.17 was used)
- `TaxiNodes.csv`, the game's table: `https://wago.tools/db2/TaxiNodes/csv?build=<the game's build>`

## The run

In `tools/`. `W` is the folder for intermediate files, `MAPS` for the atlas, `A=../ForeverOverlayMap`.

```sh
n() { node --max-old-space-size=12000 --no-warnings --experimental-transform-types --import ./hook.mjs "$@"; }
I="30 33 36 ..."     # instances that have ground of their own

# 1. facts: names, transport, bosses, who stands where, the game's icons
n facts.mjs $R $W $I
n inns.mjs $R $W QuestieDB_Forever.toc
n services.mjs $R $W QuestieDB_Forever.toc
n icons_peek.mjs $R $W/icons '<names>'          # the second column of ICONS in icons.py

# 2. open ground: the continents 0 and 1, Zephras Isle 2991
for w in 0 1 2991; do n ground.mjs $R $W $w prep; done      # these teach which textures are roads
for w in 0 1 2991; do for p in 0 1 2 3 4; do n ground.mjs $R $W $w $p/5 & done; wait; uv run sheet.py $W $w; done
for i in $I; do n ground.mjs $R $W $i prep && n ground.mjs $R $W $i 0/1 && uv run sheet.py $W $i; done
for w in 0 1 2991 $I; do uv run sheet.py $W $w kinds; done  # what each yard is

# 3. rooms, sorted into storeys one can walk over
n storeys.mjs $R $W city1455 city1458 34 43 ...
uv run storey.py $W atlas - .5 city1455 city1458 34 43 ...

# 4. the atlas: a picture and a config for each map; the addon takes the names and places from it
uv run atlas.py $W $MAPS

# 5. the addon's files, in this order (overlay_tiles.py empties Tiles/)
uv run overlay_tiles.py $W $MAPS $A
uv run overlay_dungeons.py $W $MAPS $A TaxiNodes.csv
n liquids.mjs $R $W/liquids city1455 city1458 36 43 ...     # every place with liquid under a roof
uv run overlay_liquids.py $W/liquids/liquids.json $A
uv run overlay_sea.py $A/Art/sea.png
uv run overlay_masks.py $A
uv run overlay_pack.py $A/Tiles <new Tiles>                 # then put the new folder in place of the old
```

Lists shown as `...` are game instance numbers.

## Good to know

- `overlay_masks.py` has to run again after every change to the tiles. Run before packing, as for 0.7.12, it also counts parts so faint that packing drops them (under 1 %). That is harmless.
- `overlay_pack.py` keeps 8 bits a texel on purpose: the game shows 4-bit palettes as green squares.
- The scripts were moved here from a larger project after 0.7.12 was built. `overlay_sea.py` and `overlay_masks.py` were run again here; the full run from the game's files was not.

## The offline test

```sh
luajit tests/addon_test.lua ForeverOverlayMap /tmp/dump      # and with a real Lua 5.1
uv run --with pillow --with numpy tests/addon_test.py /tmp/dump ForeverOverlayMap <screenshots> <pictures> <scene>=<shot> ...
```

Set `DUNGEON=1` to try every storey, `TOUR=1` to walk the open world, `FUZZ=<seed>` for random actions, `GARBAGE=1` to measure garbage.
