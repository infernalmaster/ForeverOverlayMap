# /// script
# requires-python = ">=3.10"
# dependencies = ["pillow>=10.1", "numpy", "scipy"]
# ///
"""The liquids under a roof told apart: overlay_tiles.py and overlay_dungeons.py make one layer of them, "lava"; this parts it in lava, water and slime.

    uv run overlay_liquids.py <liquids.json of liquids.mjs> <addon folder> [folder for a copy of the tiles made or renamed]

After those two, before overlay_masks.py and overlay_pack.py. Changes Tiles/, Data.lua and Dungeons.lua; a second run changes nothing.
"""
import collections, json, re, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd
L, TO, COPY = json.loads(Path(sys.argv[1]).read_text()), Path(sys.argv[2]), Path(sys.argv[3]) if len(sys.argv) > 3 else None
C, ROOM, KINDS = 254, 40, ("lava", "water", "slime"); count = collections.Counter()
def near(rooms, u, v, w, h):                                          # which kind lies nearest, by yards from the corner of the place less ROOM
    kinds = sorted({r["kind"] for r in rooms}); n = (int(h) + 2 * ROOM, int(w) + 2 * ROOM)
    if len(kinds) == 1: return kinds, None
    far, on = [], []
    for k in kinds:
        im = Image.new("1", n[::-1]); d = ImageDraw.Draw(im)
        for r in rooms:
            if r["kind"] == k: t = r["tris"]; [d.polygon([(t[i + j] - u + ROOM, t[i + j + 1] - v + ROOM) for j in (0, 2, 4)], fill=1) for i in range(0, len(t), 6)]
        a = np.asarray(im); on.append(a); far.append(nd.distance_transform_edt(~a) if a.any() else np.full(n, 1e9))
    both = np.sum(on, axis=0) > 1
    if both.any(): print("   lie over each other:", kinds, int(both.sum()), "square yards")
    return kinds, np.argmin(far, axis=0)
def part(key, place, r, text):                                       # one "lava={...}" of a level
    kinds, which = place; o = {k: {"l": {}, "f": {}} for k in KINDS}
    for q, body in re.findall(r"([lf])=\{((?:\[\d+\]=\"\d*\",?)*)\}", text):
        for y, row in re.findall(r"\[(\d+)\]=\"(\d*)\"", body):
            for x, c in enumerate(row):
                y_ = int(y)
                if c == "0": continue
                old = TO / "Tiles" / key / f"{r:g}_lava_{q}_{x}_{y_}.png"; G = C / r
                if which is None: got = {kinds[0]: None}
                else:
                    n = 128 if q == "f" else 256; i = (np.arange(n) * 2 if q == "f" else np.arange(n) - .5) / r
                    at = lambda k, size: np.clip((i + k * G + ROOM).astype(int), 0, size - 1); m = which[np.ix_(at(y_, which.shape[0]), at(x, which.shape[1]))]
                    if c == "2": here = set(np.unique(m)); assert len(here) == 1, (key, r, x, y_, "a full tile of two liquids"); got = {kinds[here.pop()]: None}
                    else:
                        a = np.asarray(Image.open(old).convert("RGBA")); got = {k: np.where((m == j)[..., None], a, 0).astype("u1") for j, k in enumerate(kinds)}; got = {k: v for k, v in got.items() if v[..., 3].max() > 24}
                        if len(got) == 1: got = {next(iter(got)): None}
                for k, a in got.items():
                    o[k][q][x, y_] = int(c)
                    if c == "2": continue
                    new = old.with_name(old.name.replace("_lava_", f"_{k}_")); data = old.read_bytes() if a is None else None
                    if a is not None: Image.fromarray(a).save(old.with_suffix(f".{k}"), "PNG", optimize=True); count["parted"] += 1
                    elif new != old: new.write_bytes(data); count["renamed"] += 1
                    if COPY and (a is not None or new != old): t = COPY / key / new.name; t.parent.mkdir(parents=True, exist_ok=True); t.write_bytes(old.with_suffix(f".{k}").read_bytes() if a is not None else data)
                if c != "2" and (len(got) > 1 or "lava" not in got): old.unlink()
                for k, a in got.items():
                    if a is not None: old.with_suffix(f".{k}").rename(old.with_name(old.name.replace("_lava_", f"_{k}_")))
    def rows(g):
        t = collections.defaultdict(dict); [t[y].__setitem__(x, v) for (x, y), v in g.items()]
        return "{" + ",".join(f'[{y}]="' + "".join(str(t[y].get(x, 0)) for x in range(max(t[y]) + 1)) + '"' for y in sorted(t)) + "}"
    return ",".join(f"{k}={{" + ",".join(f"{q}={rows(g)}" for q, g in o[k].items() if g) + "}" for k in KINDS if any(o[k].values()))
def file(name, owner):
    f = TO / name; s = f.read_text(); out, at, places = [], 0, {}
    for m in re.finditer(r"lava=(\{(?:[^{}]|\{[^{}]*\})*\})", s):
        key = owner(s, m); u, v, w, h = map(float, re.findall(r"\{u=([\d.-]+),v=([\d.-]+),w=([\d.]+),h=([\d.]+)", s[:m.start()])[-1]); r = float(re.findall(r"\{r=([\d.]+)", s[:m.start()])[-1])
        if key not in places:
            i = {"if": "city1455", "uc": "city1458"}.get(key) or re.match(r"d(\d+)", key)[1]; print(key, i); places[key] = near(L[i], u, v, w, h)
        out += [s[at:m.start()], part(key, places[key], r, m[1])]; at = m.end()
    f.write_text("".join(out) + s[at:]); return places
a = file("Data.lua", lambda s, m: re.findall(r'(?:\["(\w+)"\]|\b(\w+))=\{u=', s[:m.start()])[-1][0] or re.findall(r'\b(\w+)=\{u=', s[:m.start()])[-1])
b = file("Dungeons.lua", lambda s, m: re.search(r'key="(\w+)"', s[m.end():])[1])
print(dict(count)); print({k: v[0] for k, v in {**a, **b}.items()})
