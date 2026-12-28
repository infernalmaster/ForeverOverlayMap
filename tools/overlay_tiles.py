# /// script
# requires-python = ">=3.10"
# dependencies = ["pillow>=10.1", "numpy", "scipy", "resvg-py"]
# ///
"""The maps of the addon: white layers on nothing, cut in tiles; the addon gives them their colour and strength.
Each continent is one map (WORLDS), cut block by block; Ironforge and the Undercity have their own.

    uv run overlay_tiles.py <out> <maps> <addon folder> [4k]     -> Tiles/ and Data.lua; <out> as of sheet.py (kinds.raw) and storeys.mjs

A level has so many texels a yard. A tile covers 254 texels of its level. A line tile is 256 x 256 with a rim of one texel more
on each side: a white line, a soft black edge round it. A fill tile is 128 x 128, half as fine, its outermost texels on the very edge.
PNG: the emptiness costs nothing on the disk; larger tiles would take more of the memory, where it is unpacked.
Data.lua: 1 a tile of its own, 2 a tile that is all full (Art/full.blp).
"""
import json, re, struct, sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
OUT, MAPS, TO = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3]); mine = sys.argv
sys.argv = ["x", str(OUT), "atlas", "-", ".5"]                       # what storey.py reads as it is loaded
import numpy as np, storey
sys.argv = mine                                                      # the processes started from here get ours again
from PIL import Image, ImageDraw
from scipy import ndimage as nd
MID = 32 * 1600 / 3; C = 254; FINE = "4k" in mine[4:]             # 4k: one level more, for screens of 2160 lines; more than doubles the size
def big(q, n): l, c = nd.label(q, np.ones((3, 3))); return q & (np.bincount(l.ravel(), minlength=c + 1) >= n)[l]
def blp(path, white, alpha):                                         # BLP2, DXT5: brightness and alpha, 0 to 1
    h, w = alpha.shape; B = lambda a: (np.clip(a, 0, 1) * 255 + .5).astype("i4").reshape(h // 4, 4, w // 4, 4).swapaxes(1, 2).reshape(-1, 16)
    a, g = B(alpha), B(white); hi, lo = a.max(1), a.min(1); flat = hi == lo; hi2 = np.where(flat, np.minimum(hi + 1, 255), hi); lo2 = np.where(flat & (hi == 255), 254, lo)
    step = np.rint((hi2[:, None] - a) * 7 / (hi2 - lo2)[:, None]).astype("i8").clip(0, 7); code = np.where(step == 0, 0, np.where(step == 7, 1, step + 1)).astype("u8")   # 0 the high end, 1 the low, 2 to 7 between
    bits = np.zeros(len(a), "u8"); [np.bitwise_or(bits, code[:, i] << np.uint64(3 * i), out=bits) for i in range(16)]
    shade = np.array([1, 3, 2, 0])[np.rint(g * 3 / 255).astype(int)].astype("u4"); col = np.zeros(len(a), "u4"); [np.bitwise_or(col, shade[:, i] << np.uint32(2 * i), out=col) for i in range(16)]
    o = np.zeros(len(a), np.dtype([("a", "<u8"), ("c0", "<u2"), ("c1", "<u2"), ("i", "<u4")])); o["a"] = hi2.astype("u8") | lo2.astype("u8") << np.uint64(8) | bits << np.uint64(16); o["c0"] = 0xFFFF; o["i"] = col; d = o.tobytes()
    path.parent.mkdir(parents=True, exist_ok=True); path.write_bytes(b"BLP2" + struct.pack("<I4B2I", 1, 2, 8, 7, 0, w, h) + struct.pack("<16I", 1172, *[0] * 15) + struct.pack("<16I", len(d), *[0] * 15) + bytes(1024) + d)
STEPS = 16                                                            # shades of alpha and of white: more are not seen, and pack worse
def png(path, white, alpha):
    B = lambda a: Image.fromarray((np.rint(np.clip(a, 0, 1) * (STEPS - 1)) * 255 / (STEPS - 1) + .5).astype("u1")); g = B(np.where(alpha > 0, white, 0)); path.parent.mkdir(parents=True, exist_ok=True); Image.merge("RGBA", (g, g, g, B(alpha))).save(path, optimize=True)
BLOCK, EDGE = 2032, 256                                               # yards of the land cut at once: whole tiles of every level; and what is looked at round it
WORLDS = {"ek": (0, "Eastern Kingdoms"), "kal": (1, "Kalimdor"), "zep": (2991, "Zephras Isle")}; ROCKS = (1453, 1454, 1456, 1457)   # cities on open ground, whose rock is drawn
def zones(w): return [z for z in (json.loads(f.read_text()) for f in sorted((MAPS / "zones").glob("*.json"))) if z["world"] == w and z["yards_per_pixel"] == 1]
def world(key):
    w = WORLDS[key][0]; s = json.loads((OUT / f"w{w}/sheet.json").read_text())
    return dict(key=key, u=s["u"], v=s["v"], w=s["w"], h=s["h"], yd=1, levels=(4,) * FINE + (2, 1, .5, .25, .125), world=w), zones(w)
def land(p, name, bx, by):                                            # a layer of a block, and the yard its first cell is at
    f = OUT / f"w{p['world']}/kinds.raw"; x, y = bx * BLOCK - EDGE, by * BLOCK - EDGE; n = BLOCK + 2 * EDGE; k = np.zeros((n, n), "u1")
    a, b, c, d = max(y, 0), min(y + n, p["h"]), max(x, 0), min(x + n, p["w"]); k[a - y:b - y, c - x:d - x] = np.memmap(f, "u1", "r", shape=(p["h"], p["w"]))[a:b, c:d]
    if name == "water": q = (k & 1) > 0; return big(q | (k == 0) if p["world"] != 2991 else q, 60), x, y          # what nobody has looked at is open sea
    if name == "road": return big(nd.binary_closing((k & 2) > 0, iterations=2), 150), x, y
    if name == "house": return big((k & 4) > 0, 12), x, y
    q = np.zeros_like(k, bool)
    for z in zones(p["world"]):
        if z["id"] in ROCKS: a, b = z["origin"]["v"] - p["v"] - y, z["origin"]["u"] - p["u"] - x; q[max(a, 0):max(a + z["height"], 0), max(b, 0):max(b + z["width"], 0)] = True
    if not q.any(): return q, x, y
    r = nd.binary_closing((k & 8) > 0, iterations=5) & ~((k & 5) > 0); r = big(r, 900); r = ~big(~r, 900); return r & q, x, y
SG = {"water": 1.5, "road": 1.4, "house": .7, "rock": 2.}
def city(key, n, slug):                                               # under a roof: storeys, the one with most to walk on
    f = OUT / f"scity{n}/a.json"; m = storey.floors(json.loads(f.read_text())); storey.YDS = .5; sh = lambda a: storey.shrink(a.astype("f4"), 2) > .5; rooms = {}
    for l in m["levels"]: ink = storey.plain(f, m, l); rooms[l] = m["white"], ink
    l = m["main"]; room, ink = rooms[l]; wet = sh(~np.isnan(storey.load(f, l, m, "liq", "f4")) & np.isnan(storey.load(f, l, m, "y", "f4"))) & room; floor = room & ~wet
    other = np.any([r for n, (r, _) in rooms.items() if n != l], axis=0) & ~nd.binary_dilation(room, iterations=2)
    z = json.loads((MAPS / f"zones/{n}-{slug}-L{l}.json").read_text()); h, w = room.shape
    return dict(key=key, u=m["u"], v=m["v"], w=w / 2, h=h / 2, yd=.5, levels=(8,) * FINE + (4, 2, 1, .5)), {"floor": (floor, 1.), "lava": (big(wet, 40), 1.2), "step": (nd.binary_dilation(ink & nd.binary_erosion(floor, iterations=3)), .8), "other": (big(other, 200), 1.)}, [z]
def line(f, w): g = np.hypot(*np.gradient(f)) + 1e-3; return np.clip(w / 2 + .5 - np.abs(f - .5) / g, 0, 1) * (np.abs(f - .5) < .45)
def cut(job):
    p, name, mask, sg, r, block = job; key, yd = p["key"], p["yd"]; got = {"l": {}, "f": {}}; G = C / r; coarse = 1 / r / yd   # cells of the mask a texel
    if block: (mask, ox, oy), n = land(p, name, *block), int(BLOCK / G); X, Y = (range(b * n, b * n + n) for b in block)
    else: ox = oy = 0; X, Y = (range(int(np.ceil(p[q] / G))) for q in "wh")
    if not mask.any(): return key, r, name, got
    if mask.all():
        if name == "water": got["f"] = {(x, y): 2 for y in Y for x in X}
        return key, r, name, got
    if coarse > 1 and name in ("road", "house", "step"): mask = nd.distance_transform_edt(~mask) <= .9 * coarse     # from afar the narrow ones would go
    f = np.pad(nd.gaussian_filter(mask.astype("f4"), max(sg, .55 * coarse)), 1, mode="edge" if block else "constant")
    for ty in Y:
        for tx in X:
            at = lambda i, k, o: 1 + (i / r + k * G - o) / yd - .5                           # the mask's cell at texel edge i
            a, b, c, d = (int(np.clip(q, 0, n)) for q, n in zip((at(-9, ty, oy), at(C + 9, ty, oy) + 2, at(-9, tx, ox), at(C + 9, tx, ox) + 2), (f.shape[0], f.shape[0], f.shape[1], f.shape[1]))); s = f[a:b, c:d]
            if not s.size or s.max() < .4: continue
            if s.min() > .99:                                                                 # all full: no line, and no picture of its own
                if name not in ("step", "other", "rock"): got["f"][tx, ty] = 2
                continue
            see = lambda i, j: nd.map_coordinates(f, np.meshgrid(at(i, ty, oy), at(j, tx, ox), indexing="ij"), order=1); T = f"{key}/{r:g}_{name}_%s_{tx}_{ty}.png"
            i = np.arange(-9, C + 9) + .5; q = see(i, i); fine = FINE and r == p["levels"][0]; w = 6.4 if fine else 4.6 if coarse <= 1 else 3.6   # the finest is for large screens, where it is seen smaller
            if name in ("step", "other", "rock"): w *= .6
            e = line(q, w); halo = nd.gaussian_filter(line(q, w + (4.2 if fine else 3.2)), 1.8 if fine else 1.4) * .59; al = 1 - (1 - e) * (1 - halo); s = np.s_[8:-8, 8:-8]
            if e[s].max() > .1: png(TO / "Tiles" / (T % "l"), (e / np.maximum(al, 1e-3))[s], al[s]); got["l"][tx, ty] = 1
            if name in ("step", "other", "rock"): continue
            i = np.arange(C // 2 + 1) * 2.; a = np.clip((see(i, i) - .4) * 5, 0, 1)
            if a.min() > .995: got["f"][tx, ty] = 2
            elif a.max() > .02: png(TO / "Tiles" / (T % "f"), np.ones_like(a), a); got["f"][tx, ty] = 1
    return key, r, name, got
def rows(got):                                                        # {y: "0012"}: a letter a tile, from x 0; 1 a picture of its own, 2 all full
    o = {}
    for (x, y), v in got.items(): o.setdefault(y, {})[x] = v
    return {y: "".join(str(r.get(x, 0)) for x in range(max(r) + 1)) for y, r in sorted(o.items())}
def lua(o, ind=""):
    if isinstance(o, bool): return "true" if o else "false"
    if isinstance(o, dict): return "{" + ",".join((f"{k}=" if re.fullmatch(r"[a-z]\w*", str(k)) and k not in ("if",) else f"[{k}]=" if isinstance(k, int) else f'["{k}"]=') + lua(v) for k, v in o.items()) + "}"
    if isinstance(o, (list, tuple)): return "{" + ",\n".join(lua(v) for v in o) + "}"
    return json.dumps(o, ensure_ascii=False) if isinstance(o, str) else f"{o:g}" if isinstance(o, float) and abs(o) < 1000 else str(round(o, 1))
INDOORS = {"if": (17880, 21622, 616, 556), "uc": (16304, 15175, 766, 668)}  # what stands in these is not shown on the land over them
def words(p, zs):
    out, open_, far = [], "world" in p, lambda a, b: np.hypot(a["x"] - b["x"], a["y"] - b["y"])
    S = [q for q in json.loads((OUT / "services.json").read_text()) if q["world"] == (p["world"] if open_ else 0)]
    rank = {"town": 1, "area": 2, "poi": 3, "room": 2}
    for z in zs:
        for n in z["names"]:
            if n["kind"] == "zone" or n["name"] == z["name"] or not n.get("on_this_level", n.get("own", True)) or (n["kind"] == "room" and open_ and z["id"] not in ROCKS): continue
            o = {"n": n["name"], "k": rank[n["kind"]], "x": round(n["u"] - p["u"], 1), "y": round(n["v"] - p["v"], 1), "_a": n.get("area_yd2") or 0}
            if any(q["n"] == o["n"] and far(q, o) < 700 for q in out): continue
            out.append(o)
    if open_:                                                           # where one can fly from or sleep is a town, whatever the game calls it: the nearest name
        for q in S:
            if q["icon"] in ("inn", "flight"):
                a = {"x": q["u"] - p["u"], "y": q["v"] - p["v"]}; near = min((o for o in out if o["k"] < 3), key=lambda o: far(o, a)); near["k"] = 1 if far(near, a) < 130 else near["k"]
    out.sort(key=lambda o: (o["k"], -o.pop("_a")))
    ic = []; kind = {"vendors": "vendor", "ammunition": "vendor", "poisons": "vendor", "reagents": "reagent"}; feast = re.compile("Smokywood|Hallow|Supply Officer|Demon Trainer|Festival")
    def add(k, q, side, near):
        x, y = q["u"] - p["u"], q["v"] - p["v"]
        if not (0 <= x < p["w"] and 0 <= y < p["h"]) or (open_ and p["world"] == 0 and k != "dungeon" and any(0 <= q["u"] - c[0] < c[2] and 0 <= q["v"] - c[1] < c[3] for c in INDOORS.values())): return
        for o in ic:                                                    # the same service close by: one icon in their middle
            if o["k"] == k and o["s"] == side and np.hypot(o["x"] / o["n"] - x, o["y"] / o["n"] - y) < near: o["x"] += x; o["y"] += y; o["n"] += 1; return
        ic.append({"k": k, "x": x, "y": y, "s": side, "n": 1})
    for q in S:
        if not (q["icon"] == "vendors" and (not q["title"] or feast.search(q["title"]))): add(kind.get(q["icon"], q["icon"]), q, q.get("side") or "AH", 22)
    done = set()
    for z in zs:
        for k, t in (("portals", "tram"), ("dungeon_doors", "dungeon"), ("lifts", "lift"), ("boats", "boat"), ("zeppelins", "zeppelin")):
            for q in z.get(k, []):
                if (k, q["u"], q["v"]) in done: continue                # the maps of zones overlap
                done.add((k, q["u"], q["v"]))
                add(("tram" if "Tram" in q.get("name", "") else "portal") if t == "tram" else t, q, q.get("side") or "AH", 25)
    for o in ic: n = o.pop("n"); o["x"] = round(o["x"] / n, 1); o["y"] = round(o["y"] / n, 1)
    return out, ic
def art():
    A = TO / "Art"; A.mkdir(exist_ok=True); one = np.ones((8, 8)); blp(A / "full.blp", one, one)
    y, x = np.mgrid[0:256, 0:256]; r = np.hypot(x - 127.5, y - 127.5) / 127.5; m = np.clip((1 - r) / .28, 0, 1); m = (m * m * (3 - 2 * m) * 255 + .5).astype("u1"); Image.merge("RGBA", [Image.fromarray(m)] * 4).save(A / "fade.tga")      # grey as well as alpha, whichever the mask reads
    import icons                                                        # tools/icons.py: the game's own pictures (<out>/icons, from icons_peek.mjs) and outlines after them
    icons.svg(icons.ARROWS["b"][0], "", 64, fill=.4, line=9, halo=.6).save(A / "arrow.tga")
    for d in ("game", "line"): (A / d).mkdir(exist_ok=True)
    for k in "inn flight bank auction mail repair stable class profession food reagent vendor dungeon portal lift tram boat zeppelin boss".split():
        _, src, col, o, n = icons.ICONS[k]; e = icons.svg(o, n, 64, icons.white(col), line=8); e.save(A / "line" / f"{k}.tga")
        f = next((f for f in (OUT / "icons" / f"sheet-{src}_128.png", OUT / "icons" / f"sheet-{src}.png", OUT / "icons" / f"{src}.png") if f.exists()), None)
        if f: g = Image.open(f).convert("RGBA"); g = g.crop(g.getbbox()); q = 60 / max(g.size); g = g.resize((round(g.width * q), round(g.height * q)), Image.LANCZOS); e = Image.new("RGBA", (64, 64)); e.paste(g, ((64 - g.width) // 2, (64 - g.height) // 2))
        e.save(A / "game" / f"{k}.tga")
if __name__ == "__main__":
    import shutil, collections; [shutil.rmtree(TO / d, ignore_errors=True) for d in ("Tiles", "Art")]; jobs, spaces = [], {}
    def space(p, zs): n, i = words(p, zs); spaces[p["key"]] = dict(u=float(p["u"]), v=float(p["v"]), w=p["w"], h=p["h"], names=n, icons=i, levels=[dict(r=float(r)) for r in p["levels"]]); L[p["key"]] = p["levels"]
    L, got_ = {}, collections.defaultdict(lambda: {"l": {}, "f": {}})
    for key in WORLDS:
        p, zs = world(key); space(p, zs)
        jobs += [(p, a, None, SG[a], r, (x, y)) for y in range(-(-p["h"] // BLOCK)) for x in range(-(-p["w"] // BLOCK)) for a in SG for r in p["levels"]]
    for q in (("if", 1455, "ironforge"), ("uc", 1458, "undercity")): p, layers, zs = city(*q); space(p, zs); jobs += [(p, a, m, s, r, None) for r in p["levels"] for a, (m, s) in layers.items()]
    with ProcessPoolExecutor(10) as ex:
        for n, (key, r, name, got) in enumerate(ex.map(cut, jobs, chunksize=4)):
            for k in got: got_[key, r, name][k].update(got[k])
            if n % 400 == 0: print(n, "of", len(jobs), flush=True)
    for (key, r, name), got in got_.items():
        if got["l"] or got["f"]: spaces[key]["levels"][L[key].index(r)][name] = {k: rows(v) for k, v in got.items() if v}
    art(); (TO / "Data.lua").write_text("-- Made by tools/overlay_tiles.py: where the maps lie, what tiles there are, names and icons. Yards east and south.\nlocal _, ns = ...\nns.spaces = " + lua(spaces) + "\n")
    fs = list((TO / "Tiles").rglob("*.png")); print(len(fs), "tiles", sum(f.stat().st_size for f in fs) >> 20, "MB; Data.lua", (TO / "Data.lua").stat().st_size >> 10, "KB", {k: (len(s["names"]), len(s["icons"])) for k, s in spaces.items()})
