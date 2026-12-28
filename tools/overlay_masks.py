# /// script
# dependencies = ["pillow", "numpy"]
# ///
"""Which of the 4 x 4 parts of each tile have anything drawn: the addon does not lay the empty ones of a leaning map.
overlay_masks.py <addon folder>  reads its Tiles, writes its Masks.lua. To be run after every change of the tiles.
A tile is 4 hex digits, a bit a part, row by row from the upper left, the first the highest; tiles of a row go by x."""
import collections, os, pathlib, sys
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from PIL import Image
G, EDGE = 4, 2                               # EDGE: texels about a part that count too, for the game smooths the picture

def folder(d):
    rows = collections.defaultdict(dict)
    for f in os.scandir(d):
        if not f.name.endswith(".png"): continue
        level, layer, kind, x, y = f.name[:-4].split("_")
        a = np.asarray(Image.open(f.path).convert("RGBA"))[..., 3] > 0; n = a.shape[0]; s = n // G; bits = 0
        for v in range(G):
            for u in range(G):
                bits = bits * 2 + int(a[max(0, v * s - EDGE):(v + 1) * s + EDGE, max(0, u * s - EDGE):(u + 1) * s + EDGE].any())
        rows[level, layer + kind, int(y)][int(x)] = f"{bits:04x}"
    out = collections.defaultdict(lambda: collections.defaultdict(list))
    for (level, layer, y), row in sorted(rows.items()):
        out[level][layer].append(f'[{y}]="{"".join(row[x] for x in sorted(row))}"')
    return d.name, sum(map(len, rows.values())), "{" + ",".join(f'["{l}"]={{' + ",".join(f"{k}={{{','.join(r)}}}" for k, r in ls.items()) + "}" for l, ls in out.items()) + "}"

if __name__ == "__main__":
    addon = pathlib.Path(sys.argv[1]); dirs = sorted((d for d in (addon / "Tiles").iterdir() if d.is_dir()), key=lambda d: d.name)
    with ProcessPoolExecutor() as pool: done = list(pool.map(folder, dirs))
    text = "local _, ns = ...\n-- made by tools/overlay_masks.py\nns.masks = {\n" + "".join(f'["{n}"]={t},\n' for n, _, t in done) + "}\n"
    (addon / "Masks.lua").write_text(text); print(sum(n for _, n, _ in done), "tiles", len(text) >> 10, "KB")
