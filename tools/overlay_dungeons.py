# /// script
# requires-python = ">=3.10"
# dependencies = ["pillow>=10.1", "numpy", "scipy", "resvg-py"]
# ///
"""The dungeons, raids and battlegrounds of the addon. After overlay_tiles.py, for that one empties Tiles/:

    uv run overlay_dungeons.py <out> <maps> <addon folder> <TaxiNodes.csv>     -> Tiles/d*, Dungeons.lua

A storey is a map of its own. Beside its tiles goes how high its floor is, a letter for 8 yards, so that the addon finds the storey
from the height it measures (Locate.lua). TaxiNodes.csv is the game's table: wago.tools/db2/TaxiNodes/csv?build=<the game's build>.
"""
import collections, csv, json, sys, time
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
TAXI = sys.argv[4] if len(sys.argv) > 4 else None; sys.argv = sys.argv[:4]
import numpy as np, overlay_tiles as o, storey
from overlay_tiles import OUT, MAPS, TO, nd
ROUGH = {("other", 4), ("rock", 2)}                                # not cut so fine: they are half of the size; the addon then takes the next level
STEP, LETTERS = 8, [chr(c) for c in range(35, 127) if chr(c) != "\\"]                       # yards a letter; "!" is no floor
def heights(f, m, l):
    y = storey.load(f, l, m, "y", "f4"); k = int(STEP / m["yd"]); h, w = (-(-n // k) for n in y.shape); y = np.pad(y, ((0, h * k - y.shape[0]), (0, w * k - y.shape[1])), constant_values=np.nan)
    c = y.reshape(h, k, w, k).swapaxes(1, 2).reshape(h, w, -1); on = ~np.isnan(c); c = np.sort(np.where(on, c, np.inf), -1); n = on.sum(-1)
    z = np.where(n > k * k * .04, np.take_along_axis(c, np.maximum(n // 2, 0)[..., None].clip(0, k * k - 1), -1)[..., 0], np.nan)      # the middle one
    if np.isnan(z).all(): return None
    lo = float(np.nanmin(z)); st = max(.5, (float(np.nanmax(z)) - lo) / (len(LETTERS) - 1))
    return dict(low=round(lo, 1), step=round(st + .0005, 3), rows=["".join("!" if np.isnan(v) else LETTERS[min(len(LETTERS) - 1, int(round((v - lo) / st)))] for v in r).rstrip("!") for r in z])
def config(z, p):                                                     # its names, bosses and doors
    zz = dict(z); zz.update(portals=[], dungeon_doors=[], lifts=z.get("lifts", []), boats=[], zeppelins=[]); names = []
    for n in z["names"]:
        if n["kind"] != "zone" and n.get("on_this_level", True) and n["name"] != z["name"] and not any(q["n"] == n["name"] for q in names): names.append({"n": n["name"], "k": 2, "x": round(n["u"] - p["u"], 1), "y": round(n["v"] - p["v"], 1), "_a": n.get("area_yd2") or n.get("area") or 0})
    names.sort(key=lambda n: -n.pop("_a")); icons = []; seen = set()
    for b in z.get("bosses", []):
        if b.get("u") is None or not b.get("on_this_level", True) or b["name"] in seen: continue
        seen.add(b["name"]); at = {"x": round(b["u"] - p["u"], 1), "y": round(b["v"] - p["v"], 1)}; icons.append({"k": "boss", "s": "AH", **at}); names.insert(0, {"n": b["name"], "k": 3, "b": True, **at})
    for e in z.get("entrances", []):
        if e.get("on_this_level", True): icons.append({"k": "dungeon", "s": "AH", "x": round(e["u"] - p["u"], 1), "y": round(e["v"] - p["v"], 1)})
    return names, icons
def space(p, z, got, **more):
    n, i = config(z, p); return dict(u=float(p["u"]), v=float(p["v"]), w=p["w"], h=p["h"], names=n, icons=i, **more, levels=[dict(r=float(r), **{a: {k: o.rows(v) for k, v in g.items() if v} for a, g in got[r].items() if g["l"] or g["f"]}) for r in p["levels"]])
def one(job):
    i, key, js, src = job; z = json.loads(Path(js).read_text()); got = collections.defaultdict(dict)
    f = Path(src); m = storey.floors(json.loads(f.read_text())); l = z["level"]; storey.YDS = .5; storey.WALL = 3; k = round(.5 / m["yd"]); sh = lambda a: storey.shrink(a.astype("f4"), k) > .5
    for q in m["levels"]:                                         # the others are shown faintly round it
        if q != l: a = sh(~np.isnan(storey.load(f, q, m, "y", "f4"))); other = a if q == m["levels"][0] or "other" not in locals() else other | a
    ink = storey.plain(f, m, l); room = m["white"]; other = np.zeros_like(room) if len(m["levels"]) == 1 else other
    wet = sh(~np.isnan(storey.load(f, l, m, "liq", "f4")) & np.isnan(storey.load(f, l, m, "y", "f4"))) & room; floor = room & ~wet; h, w = room.shape
    p = dict(key=key, u=m["u"], v=m["v"], w=w / 2, h=h / 2, yd=.5, levels=(4, 2, 1, .5))
    L = {"floor": (floor, 1.), "lava": (o.big(wet, 40), 1.2), "step": (nd.binary_dilation(ink & nd.binary_erosion(floor, iterations=3)), .8), "other": (o.big(other & ~nd.binary_dilation(room, iterations=2), 200), 1.)}
    for r in p["levels"]:
        for a, (mask, sg) in L.items():
            if (a, r) not in ROUGH: got[r][a] = o.cut((p, a, mask, sg, r, None))[3]
    return i, key, space(p, z, got, roof=True, floor=heights(f, m, l))
def sheet(i, key):
    s = json.loads((OUT / f"w{i}/sheet.json").read_text()); return dict(key=key, u=s["u"], v=s["v"], w=s["w"], h=s["h"], yd=1, levels=(2, 1, .5, .25), world=i)
def piece(job):                                                        # a block of open ground: one layer
    i, key, a, r, x, y = job; return (i, key, a, r), o.cut((sheet(i, key), a, None, o.SG[a], r, (x, y)))[3]
def land(p, name, bx, by):                                            # of an instance: its rock is drawn everywhere, and what nobody has looked at is not sea
    f = OUT / f"w{p['world']}/kinds.raw"; x, y = bx * o.BLOCK - o.EDGE, by * o.BLOCK - o.EDGE; n = o.BLOCK + 2 * o.EDGE; k = np.zeros((n, n), "u1")
    a, b, c, d = max(y, 0), min(y + n, p["h"]), max(x, 0), min(x + n, p["w"]); k[a - y:b - y, c - x:d - x] = np.memmap(f, "u1", "r", shape=(p["h"], p["w"]))[a:b, c:d]
    if name == "water": return o.big((k & 1) > 0, 60), x, y
    if name == "road": return o.big(nd.binary_closing((k & 2) > 0, iterations=2), 150), x, y
    if name == "house": return o.big((k & 4) > 0, 12), x, y
    r = nd.binary_closing((k & 8) > 0, iterations=5) & ~((k & 5) > 0); r = o.big(r, 900); return ~o.big(~r, 900), x, y
o.land = land
if __name__ == "__main__":
    t = time.time(); import shutil; [shutil.rmtree(d) for d in (TO / "Tiles").glob("d[0-9]*")]; jobs = []; ground = {}
    for js in sorted((MAPS / "dungeons").glob("*.json")):
        z = json.loads(js.read_text()); i, part = z["id"], z.get("part")
        if str(part).startswith("ground"):
            if i not in ground: ground[i] = z
            continue
        for f in ([OUT / f"s{i}/{part}.json"] if part else sorted((OUT / f"s{i}").glob("*.json"))):
            m = json.loads(f.read_text())
            if (m["u"], m["v"]) == (z["origin"]["u"], z["origin"]["v"]) and z["level"] in m["levels"]: jobs.append((i, f"d{i}{f.stem}{z['level']}", str(js), str(f))); break
        else: print("no layers for", js.name)
    D = collections.defaultdict(list)
    with ProcessPoolExecutor(10) as ex:
        got = {i: {r: {a: {"l": {}, "f": {}} for a in o.SG} for r in (2, 1, .5, .25)} for i in ground}; P = {i: sheet(i, f"d{i}g") for i in ground}
        A = ex.map(piece, [(i, p["key"], a, r, x, y) for i, p in P.items() for a in o.SG for r in p["levels"] if (a, r) not in ROUGH for y in range(-(-p["h"] // o.BLOCK)) for x in range(-(-p["w"] // o.BLOCK))], chunksize=4); B = ex.map(one, jobs)
        for (i, key, a, r), c in A: [got[i][r][a][k].update(c[k]) for k in c]
        for i, z in ground.items(): D[i].append({**space(P[i], z, got[i]), "key": P[i]["key"]})
        for i, key, s in B: s["key"] = key; D[i].append(s)
    T = [(int(q["ID"]), *(round(float(q[f"Pos_{k}"]), 1) for k in range(3))) for q in csv.DictReader(open(TAXI)) if q["ContinentID"] in ("0", "1") and int(q["Flags"]) & 3]      # those a player can fly from
    (TO / "Dungeons.lua").write_text("-- Made by tools/overlay_dungeons.py: the storeys of dungeons, raids and battlegrounds by the game's number of the instance;\n-- flight masters: number, north, west, height.\nlocal _, ns = ...\nns.dungeons = " + o.lua({k: v for k, v in sorted(D.items())}) + "\nns.flights = {" + ",".join("{%d,%g,%g,%g}" % q for q in T) + "}\n")
    fs = [q for d in (TO / "Tiles").glob("d[0-9]*") for q in d.rglob("*.png")]; print(len(jobs) + len(ground), "maps of", len(D), "places,", len(fs), "tiles", sum(f.stat().st_size for f in fs) >> 20, "MB; Dungeons.lua", (TO / "Dungeons.lua").stat().st_size >> 10, "KB;", len(T), f"flight masters; {time.time() - t:.0f} s")
