"""Signs for a tree, drawn as text: # black, o white, . what is under it. The big one is for a tree over 20 yards tall."""
import json
import numpy as np
from PIL import Image
SIGNS = {
    "round": ("Leafy tree with a trunk", """
..#####..
.#ooooo#.
#ooooooo#
#ooooooo#
#oooooo##
.#ooo###.
..#####..
....#....
....#....
...###...""", """
.###.
#ooo#
#oo##
.###.
..#..
..#.."""),
    "pine": ("Fir with a trunk", """
....#....
...###...
...###...
..#####..
...###...
..#####..
.#######.
..#####..
.#######.
#########
....#....
....#....""", """
..#..
.###.
..#..
.###.
#####
..#.."""),
    "solid": ("Solid crown with a trunk", """
..###..
.#####.
#######
#######
.#####.
...#...
...#...
...#...""", """
.###.
#####
.###.
..#..
..#.."""),
    "tent": ("Light fir, outline", """
....#....
...#o#...
...#o#...
..#ooo#..
..#ooo#..
.#ooooo#.
.#ooooo#.
#ooooooo#
#########
....#....
....#....""", """
..#..
.#o#.
.#o#.
#ooo#
#####
..#.."""),
    "tuft": ("Small star", """
#..#..#
.#.#.#.
..###..
###.###
..###..
.#.#.#.
#..#..#""", """
#.#.#
.###.
##.##
.###.
#.#.#"""),
    "dots": ("Just a dot", """
.##.
####
####
.##.""", """
##
##"""),
    "pine-line": ("Fir in tiers, outline", """
....#....
...#o#...
..#ooo#..
...#o#...
..#ooo#..
.#ooooo#.
..#ooo#..
.#ooooo#.
#ooooooo#
#########
....#....
....#....""", """
..#..
.#o#.
.#o#.
#ooo#
#####
..#.."""),
    "crown-line": ("Crown with a trunk, outline", """
..###..
.#ooo#.
#ooooo#
#ooooo#
.#####.
...#...
...#...
...#...""", """
.###.
#ooo#
.###.
..#..
..#.."""),
}
def sign(t):
    r = t.strip("\n").split("\n"); return np.array([[c for c in x] for x in r])
def plant(bare, lay, m, name, clear=1):
    """The picture with a tree's sign at each tree; none on a road, a house or water, and none over another."""
    from scipy import ndimage as nd
    out = bare.copy(); H, W = out.shape; (tx, ty), yd = m["tl"], m["yd"]
    shut = nd.binary_dilation((np.array(Image.open(lay / "road.png")) > 0) | (np.array(Image.open(lay / "shut.png")) > 0), iterations=1); taken = np.zeros((H, W), bool)
    kinds = {o["file"]: o["kind"] for o in json.loads((lay / "tree-models.json").read_text())}        # trees.mjs: bushes and banners are left out
    trees = [t for t in json.loads((lay / "trees.json").read_text()) if kinds.get(t[4])]; count = {}
    pick = {k: [sign(s) for s in SIGNS[n][1:]] for k, n in ({"leafy": "crown-line", "fir": "pine-line"} if name == "kinds" else {"leafy": name, "fir": name}).items()}
    for x, y, rad, tall, _ in sorted(trees, key=lambda t: -t[3]):                       # the tall ones first: they keep their place
        kind = kinds[_]; s = pick[kind][0 if tall > (8 if kind == "fir" else 20) else 1]; h, w = s.shape; a, b = round((x - tx) * yd) - w // 2, round((y - ty) * yd) - h // 2
        if a < 0 or b < 0 or a + w > W or b + h > H: continue
        at = np.s_[b:b + h, a:a + w]; k = s != "."
        if (shut[at] & k).any() or taken[at].any(): continue
        count[kind] = count.get(kind, 0) + 1; o = out[at]; o[s == "#"] = False; o[s == "o"] = True; taken[max(0, b - clear):b + h + clear, max(0, a - clear):a + w + clear] = True
    print(name, "drawn", count, "of", len(trees)); return out
