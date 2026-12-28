# /// script
# requires-python = ">=3.10"
# dependencies = ["pillow>=10.1", "numpy", "scipy"]
# ///
"""The atlas: a 1-bit picture (1 = white) and a config of the same name for every map, from sheet.py, storey.py and facts.mjs.

    uv run atlas.py <out> <maps>     -> <maps>/{zones,dungeons}/*.{png,json}, index.json, transport.json, bosses.json
"""
import json, re, sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
import numpy as np
from PIL import Image
from scipy import ndimage as nd
OUT, TO = Path(sys.argv[1]), Path(sys.argv[2]); B = 1600 / 3; MID = 32 * B; CELL = B / 16
F = json.loads((OUT / "facts.json").read_text()); AREA = {i: (n, p) for i, n, p in F["area"]}; BOSS = {k: v for k, v in F["bosses"]}; MISS = {k: v for k, v in F["missing"]}; NAME = {e["id"]: e["name"] for e in F["entries"]}; KIND = {e["id"]: e["kind"] for e in F["entries"]}
def zone_of(a):
    while a in AREA and AREA[a][1]: a = AREA[a][1]
    return a
INNS = json.loads((OUT / "inns.json").read_text()) if (OUT / "inns.json").exists() else []
for w in {i["world"] for i in INNS}:                               # the place each stands in
    g = np.fromfile(OUT / f"areas/{w}.i32", "i4").reshape(1024, 1024)
    for i in INNS:
        if i["world"] == w: a = int(g[int(i["v"] / CELL), int(i["u"] / CELL)]); i["place"] = AREA[a][0] if a in AREA and AREA[zone_of(a)][0] == i["zone"] else i["zone"]   # over a city in a mountain lies another zone
WORLD = {0: "Eastern Kingdoms", 1: "Kalimdor", 2991: "Zephras Isle"}; CITIES = {1455: "city1455", 1458: "city1458"}; OPEN_CITIES = {1453, 1454, 1456, 1457}
RECT_OF = {30: 1459, 489: 1460, 2996: 1460, 529: 1461, 2997: 2524}; TWIN = {2875: 2853}; JUNK = re.compile(r"\*\*\*|unused|programmer|reuse|do not use|^test\b", re.I)
slug = lambda s: re.sub(r"[^a-z0-9]+", "-", s.lower().replace("'", "")).strip("-")
class Frame:                                                         # a picture's place in the world, and how a point falls on it
    def __init__(s, u, v, w, h, yd): s.u, s.v, s.w, s.h, s.yd = u, v, w, h, yd
    def has(s, p, m=0): return s.u - m <= p["u"] < s.u + s.w * s.yd + m and s.v - m <= p["v"] < s.v + s.h * s.yd + m
    def put(s, p): x, y = (p["u"] - s.u) / s.yd, (p["v"] - s.v) / s.yd; return {"px": round(x), "py": round(y), "x": round(x / s.w * 100, 2), "y": round(y / s.h * 100, 2)}
    def head(s): return {"width": s.w, "height": s.h, "yards_per_pixel": s.yd, "origin": {"u": s.u, "v": s.v}, "world_rect": {"north": round(MID - s.v, 1), "south": round(MID - s.v - s.h * s.yd, 1), "west": round(MID - s.u, 1), "east": round(MID - s.u - s.w * s.yd, 1)}}
def names(world, fr, own, city):
    G = np.fromfile(OUT / f"areas/{world}.i32", "i4").reshape(1024, 1024); a, b = int(fr.u / CELL), int(fr.v / CELL); c, d = int((fr.u + fr.w * fr.yd) / CELL) + 1, int((fr.v + fr.h * fr.yd) / CELL) + 1; a, b = max(a, 0), max(b, 0); g = G[b:d, a:c]; out = []
    def lay(m, name, kind, zone, mine):
        if m.sum() < (3 if kind == "zone" else 1) or not name or JUNK.search(name): return
        e = nd.distance_transform_edt(np.pad(m, 1))[1:-1, 1:-1]; y, x = np.unravel_index(e.argmax(), e.shape); r = m[y]; i = j = x
        while i > 0 and r[i - 1]: i -= 1
        while j < len(r) - 1 and r[j + 1]: j += 1
        ys, xs = np.nonzero(m); p = {"u": round((a + x + .5) * CELL, 1), "v": round((b + y + .5) * CELL, 1)}
        if not fr.has(p): return
        k = CELL / fr.yd; q = lambda u, v: [int(np.clip(round((u * CELL - fr.u) / fr.yd), 0, fr.w)), int(np.clip(round((v * CELL - fr.v) / fr.yd), 0, fr.h))]
        out.append({"name": name, "kind": kind, "zone": zone, "own": mine, **fr.put(p), **p, "room": {"width": round((j - i + 1) * k), "height": round(2 * (e.max() - .5) * k)}, "bbox": q(a + xs.min(), b + ys.min()) + q(a + xs.max() + 1, b + ys.max() + 1), "area_yd2": round(float(m.sum()) * CELL * CELL)})
    ids = [int(i) for i in np.unique(g) if i in AREA]; zones = {i: zone_of(i) for i in ids}
    for i in ids:
        z = zones[i]
        if i != z and (own is None or z == own or not city): lay(g == i, AREA[i][0], "area", AREA[z][0], own is None or z == own)
    for z in set(zones.values()):
        if z != own: lay(np.isin(g, [i for i in ids if zones[i] == z]), AREA[z][0], "zone", AREA[z][0], own is None)
    def cell(p): y, x = int(p["v"] / CELL), int(p["u"] / CELL); return zone_of(int(G[y, x])) if 0 <= y < 1024 and 0 <= x < 1024 else 0
    for p in F["places"]:                                            # towns and points of interest: the better place for a name the areas have too
        if p["world"] != world or p["kind"] == "area" or not fr.has(p): continue
        old = next((o for o in out if o["name"] == p["name"]), None); z = cell(p); e = {"name": p["name"], "kind": p["kind"], "zone": AREA.get(z, ("",))[0], "own": own is None or z == own, **fr.put(p), "u": p["u"], "v": p["v"]}
        if old: old.update(kind=p["kind"], **fr.put(p), u=p["u"], v=p["v"]); old.pop("room")
        else: out.append(e)
    had = {o["name"] for o in out} | {AREA[own][0] if own in AREA else ""}; seen = set()
    for r in sorted(F["rooms"].get(str(world), []), key=lambda r: -r["area"]):      # buildings, mines, and a city's quarters
        if r["name"] in had or r["name"] in seen or JUNK.search(r["name"]) or not fr.has(r) or (not city and world in WORLD and r["of"] > 8): continue
        z = cell(r); seen.add(r["name"]); out.append({"name": r["name"], "kind": "room", "zone": AREA.get(z, ("",))[0], "own": own is None or z == own or city, **fr.put(r), "u": r["u"], "v": r["v"], "z": r["z"], "area_yd2": r["area"]})
    rank = {"zone": 0, "town": 1, "area": 2, "poi": 3, "room": 4}; return sorted(out, key=lambda o: (not o["own"], rank[o["kind"]], -o.get("area_yd2", 0)))
def transport(world, fr):
    on = lambda p: p["world"] == world and fr.has(p); pick = lambda l, k: [{"to": [s["name"] for s in e["stops"] if s is not q], "name": q["name"], "side": e["side"], "path": e["path"], **{a: q[a] for a in "xyzuv"}, **fr.put(q)} for e in l if e["kind"] == k for q in e["stops"] if on(q)]
    def pt(p): d = fr.put(p); return {**{k: v for k, v in p.items() if k not in ("x", "y")}, "world_x": p["x"], "world_y": p["y"], **d}
    def stops(k): out = []; [out.append({"name": q["name"], "to": [s["name"] for s in e["stops"] if (s["u"], s["v"], s["z"]) != (q["u"], q["v"], q["z"])], "side": e["side"], **{x: y for x, y in pt(q).items() if x not in ("name", "world", "arrive_ms", "depart_ms")}}) for e in F["lines"] if e["kind"] == k for q in e["stops"] if on(q)]; u = {(o["name"], tuple(o["to"]), o["px"], o["py"]): o for o in out}; return list(u.values())
    por = [{"kind": p["kind"], "name": p["name"], "end": end, **{k: v for k, v in pt(p[end]).items() if k != "world"}} for p in F["portals"] for end in ("from", "to") if on(p[end])]
    return {"innkeepers": [{k: v for k, v in pt(n).items() if k != "world"} for n in INNS if on(n)], "flight_masters": [{k: v for k, v in pt(n).items() if k != "world"} for n in F["flight_masters"] if on(n)], "boats": stops("ship"), "zeppelins": stops("zeppelin"), "trams": stops("tram"), "lifts": stops("lift"), "portals": por, "dungeon_doors": [{k: v for k, v in pt(d).items() if k != "world"} for d in F["doors"] if on(d)]}
sheets = {}
def cut(world, u0, v0, u1, v1):
    if world not in sheets: s = json.loads((OUT / f"w{world}/sheet.json").read_text()); sheets[world] = s, np.memmap(OUT / f"w{world}/ink.raw", "u1", "r", shape=(s["h"], s["w"]))
    s, ink = sheets[world]; vv, uu = np.arange(v0, v1)[:, None], np.arange(u0, u1)[None]
    out = (vv % 5 == 0) & ((uu + (vv // 5 % 2) * 5) % 10 < 5) if world in (0, 1) else ((uu + vv) % 6 == 0) & (vv % 2 == 0)      # past the squares: the sea, or nothing at all
    a, b, c, d = max(u0, s["u"]), max(v0, s["v"]), min(u1, s["u"] + s["w"]), min(v1, s["v"] + s["h"])
    for f in (OUT / f"w{world}").glob("*-*.raw"):
        x, y = (int(k) for k in f.stem.split("-")); p, q, i, j = max(a, int(x * B)), max(b, int(y * B)), min(c, int((x + 4) * B)), min(d, int((y + 4) * B))
        if p < i and q < j: out[q - v0:j - v0, p - u0:i - u0] = ink[q - s["v"]:j - s["v"], p - s["u"]:i - s["u"]] > 0
    return out
def save(path, white, conf): Image.fromarray(white).save(path.with_suffix(".png"), optimize=True); path.with_suffix(".json").write_text(json.dumps(conf, ensure_ascii=False, indent=1)); return {"file": str(path.with_suffix(".png").relative_to(TO)), "config": str(path.with_suffix(".json").relative_to(TO)), **{k: conf[k] for k in ("id", "name", "kind", "width", "height", "yards_per_pixel") if k in conf}, **{k: conf[k] for k in ("world", "part", "level") if conf.get(k) is not None}}
def rect(m): r = m["rect"]; return round(MID - r["maxY"]), round(MID - r["maxX"]), round(MID - r["minY"]), round(MID - r["minX"])
def zone(m):
    u0, v0, u1, v1 = rect(m); w = m["continent"]; fr = Frame(u0, v0, u1 - u0, v1 - v0, 1); city = m["id"] in OPEN_CITIES; own = next((i for i, (n, p) in AREA.items() if n == m["name"] and p == 0), None)
    if own is None: own = m.get("area") or -1
    f = TO / "zones" / f"{m['id']}-{slug(m['name'])}"; return [save(f, ~cut(w, u0, v0, u1, v1), {"id": m["id"], "name": m["name"], "kind": "city" if city else "zone", "world": w, "world_name": WORLD[w], "image": f.name + ".png", **fr.head(), "names": names(w, fr, own, city), **transport(w, fr)})]
def floors(d):                                                       # the parts of an instance: json and a way to ask what floor lies at a point
    out = []
    for f in sorted((OUT / f"s{d}").glob("*.json")):
        j = json.loads(f.read_text())
        if "px" not in j: continue
        ok = [i for i, l in enumerate(j["levels"]) if l == 0 or j["area"][i] < .8 * j["w"] * j["h"] * j["yd"] ** 2]; j["levels"], j["area"] = [j["levels"][i] for i in ok], [j["area"][i] for i in ok]   # a "floor" as large as the whole place is the roof of thorns over it
        s = (j["h"], j["w"]); j["f"] = f; j["Y"] = {l: (np.memmap(f.with_name(f"{f.stem}-{l}.y"), "f4", "r", shape=s), np.memmap(f.with_name(f"{f.stem}-{l}.lv"), "i1", "r", shape=s)) for l in j["levels"]}; out.append(j)
    return out
def level_at(j, p, reach=4):
    r = int(reach / j["yd"]); x, y = int((p["u"] - j["u"]) / j["yd"]), int((p["v"] - j["v"]) / j["yd"]); got = {}
    if not (0 <= x < j["w"] and 0 <= y < j["h"]): return None
    for l, (Y, L) in j["Y"].items():
        s = np.s_[max(0, y - r):y + r + 1, max(0, x - r):x + r + 1]; m = L[s] == l
        if m.any(): got[l] = np.abs(Y[s][m] - p["z"]).min() if p.get("z") is not None else 0
    if not got: return None
    if p.get("z") is not None: l = min(got, key=got.get); return (l, "height") if got[l] < 12 else (l, "guess")
    return (next(iter(got)), "only floor here") if len(got) == 1 else (p["routeLevel"] if p.get("routeLevel") in got else min(got), "guess")
def inside(d, name, kind, extra, only=None):
    parts = floors(d); done = []; bosses = BOSS.get(d, []) if only is None else []; wings = [w for w in F["wings"] if w["map"] == d]; where = {}
    for j in parts:
        for i, b in enumerate(bosses):
            if i not in where and (l := level_at(j, b)): where[i] = j["part"], *l
    for j in parts:                                                  # one in the water or past the edge: the nearest floor's level
        for i, b in enumerate(bosses):
            if i not in where and (l := level_at(j, b, 40)): where[i] = j["part"], l[0], "guess"
    for i, b in enumerate(bosses):                                  # over a hole in the floor: the part whose picture he is on
        if i not in where and (j := next((j for j in parts if Frame(j["u"], j["v"], j["w"], j["h"], j["yd"]).has(b)), None)): where[i] = j["part"], j["levels"][0], "no floor here"
    ground = (OUT / f"w{d}/sheet.json").exists() if only is None else False
    keep = [j for j in parts if any(w[0] == j["part"] for w in where.values())] if where else [j for j in parts if not ground or sum(j["area"]) >= 15000]
    if only is not None: keep = parts[:1]
    for j in keep:
        fr = Frame(j["u"], j["v"], *j["px"], .5); mine = [w for w in wings if all(fr.has({"u": b[1], "v": b[2]}) for b in w["bosses"])]; title = mine[0]["name"] if len(wings) > 1 and len(mine) == 1 else name; stem = slug(title) + (f"-{j['part']}" if len(keep) > 1 and title == name else "")
        size = {}
        for l, n in zip(j["levels"], j["area"]): size[l] = n
        levels = [l for l in j["levels"] if size[l] >= 60]
        for l in levels:
            Y, L = j["Y"][l]; ns = []
            for n in j["names"]:
                if JUNK.search(n["name"]): continue
                m = j["Y"].get(n["level"], (None, L))[1] == n["level"]; y, x = np.clip(int((n["v"] - j["v"]) / j["yd"]), 0, j["h"] - 1), np.clip(int((n["u"] - j["u"]) / j["yd"]), 0, j["w"] - 1)
                if m.any():                                                                            # a bent room has its middle outside: onto the nearest floor with some room round it
                    k = max(1, int(1 / j["yd"])); c = np.pad(m[::k, ::k], 1); deep = nd.distance_transform_edt(c)[1:-1, 1:-1]; Q, P = np.ogrid[:deep.shape[0], :deep.shape[1]]; far = np.hypot(P - x / k, Q - y / k) + 5 * np.maximum(0, 10 - deep) + 1e4 * (deep == 0); q, p = np.unravel_index(far.argmin(), far.shape); y, x = int(q) * k, int(p) * k
                p = {"u": round(j["u"] + x * j["yd"], 1), "v": round(j["v"] + y * j["yd"], 1)}; ns.append({"name": n["name"], "kind": "room", **fr.put(p), **p, "z": n["z"], "level": n["level"], "on_this_level": n["level"] == l, "area_yd2": n["area"]})
            bs = [{**place(b), **fr.put(b), "level": where[i][1], "level_from": where[i][2], "on_this_level": where[i][1] == l} for i, b in enumerate(bosses) if where.get(i, "?")[0] == j["part"]]
            ent = [{"name": w["name"], "u": w["entrance"][0], "v": w["entrance"][1], **fr.put(dict(u=w["entrance"][0], v=w["entrance"][1]))} for w in wings if w.get("entrance") and fr.has(dict(u=w["entrance"][0], v=w["entrance"][1]))]
            f = (TO / ("zones" if only is not None else "dungeons")) / (f"{extra['id']}-{stem}" + (f"-L{l}" if len(levels) > 1 else "")); im = np.asarray(Image.open(j["f"].with_name(f"{j['f'].stem}-{l}.png")))
            conf = {**extra, "name": title, "kind": kind, "image": f.name + ".png", "part": j["part"] if len(keep) > 1 else None, "level": l, "levels": levels, "floor_yd2": size[l], **fr.head(), "names": sorted(ns, key=lambda n: (not n["on_this_level"], -n["area_yd2"]))}
            if only is not None: conf |= transport(extra["world"], fr)
            else: conf |= {"entrances": ent, "doors_in_world": [x for x in F["doors"] if d in x["maps"]], "bosses": bs}
            done.append(save(f, im, conf))
    return done, where, wings
place = lambda b: {k: b[k] for k in ("name", "u", "v", "z", "wing", "source", "encounter", "rare", "optional") if b.get(k) is not None} | {"world_x": round(MID - b["v"], 1), "world_y": round(MID - b["u"], 1)}
def instance(d):
    name = NAME[d]; kind = "battleground" if d in (30, 489, 529, 2996, 3005) else KIND[d]; extra = {"id": d}; done, where, wings = inside(d, name, kind, extra); bosses = BOSS.get(d, [])
    if (OUT / f"w{d}/sheet.json").exists() and (not bosses or sum(w[2] != "no floor here" for w in where.values()) < len(bosses)):                # the open ground, where it matters
        s = json.loads((OUT / f"w{d}/sheet.json").read_text()); bl = json.loads((OUT / f"w{d}/prep.json").read_text())["blocks"]; rects = []
        if d in RECT_OF: rects = [rect(next(m for m in F["maps"] if m["id"] == RECT_OF[d]))]
        elif any(w.get("bounds") for w in wings): rects = [tuple(int(k) for k in w["bounds"]) for w in wings if w.get("bounds")]
        elif bosses:
            left = list(bosses)
            while left:
                g = [left.pop()]
                for a in g:
                    for b in [b for b in left if np.hypot(a["u"] - b["u"], a["v"] - b["v"]) < 900]: g.append(b); left.remove(b)
                rects.append((int(min(b["u"] for b in g)) - 300, int(min(b["v"] for b in g)) - 300, int(max(b["u"] for b in g)) + 300, int(max(b["v"] for b in g)) + 300))
        else:
            m = np.zeros((64, 64), bool); m.flat[bl] = True; l, _ = nd.label(m, np.ones((3, 3)))
            for y, x in nd.find_objects(l): rects.append((int(x.start * B), int(y.start * B), int(x.stop * B), int(y.stop * B)))
        n = 0
        for r in rects:
            r = (max(r[0], s["u"]), max(r[1], s["v"]), min(r[2], s["u"] + s["w"]), min(r[3], s["v"] + s["h"])) if d not in RECT_OF else r; ink = cut(d, *r); vv, uu = np.arange(r[1], r[3])[:, None], np.arange(r[0], r[2])[None]
            sea = (vv % 5 == 0) & ((uu + (vv // 5 % 2) * 5) % 10 < 5); void = ((uu + vv) % 6 == 0) & (vv % 2 == 0); solid = nd.uniform_filter(((ink != sea) & (ink != void)).astype("f4"), 9) > .05
            if solid.mean() < .01: continue                          # a square with nothing on it
            if d not in RECT_OF and not bosses: ys, xs = np.flatnonzero(solid.mean(1) > .004), np.flatnonzero(solid.mean(0) > .004); y0, y1, x0, x1 = max(0, ys[0] - 20), ys[-1] + 20, max(0, xs[0] - 20), xs[-1] + 20; ink = ink[y0:y1, x0:x1]; r = (r[0] + int(x0), r[1] + int(y0))
            fr = Frame(int(r[0]), int(r[1]), ink.shape[1], ink.shape[0], 1); n += 1; f = TO / "dungeons" / (f"{d}-{slug(name)}-ground" + (f"-{n}" if n > 1 else ""))
            done.append(save(f, ~ink, {"id": d, "name": name, "kind": kind, "image": f.name + ".png", "part": "ground", **fr.head(), "names": names(d, fr, None, False), "entrances": [{"name": w["name"], "u": w["entrance"][0], "v": w["entrance"][1], **fr.put(dict(u=w["entrance"][0], v=w["entrance"][1]))} for w in wings if w.get("entrance") and fr.has(dict(u=w["entrance"][0], v=w["entrance"][1]))], "doors_in_world": [x for x in F["doors"] if d in x["maps"]], "bosses": [{**place(b), **fr.put(b), **({"level": where[i][1], "level_from": where[i][2]} if i in where else {})} for i, b in enumerate(bosses) if fr.has(b)]}))
    return done
def job(j): return zone(j[1]) if j[0] == "z" else inside(CITIES[j[1]["id"]], j[1]["name"], "city", {"id": j[1]["id"], "world": j[1]["continent"], "world_name": WORLD[j[1]["continent"]]}, only=True)[0] if j[0] == "c" else instance(j[1])
if __name__ == "__main__":
    for k in ("zones", "dungeons"): (TO / k).mkdir(parents=True, exist_ok=True); [f.unlink() for f in (TO / k).glob("*.*")]
    jobs = [("c" if m["id"] in CITIES else "z", m) for m in F["maps"] if m["level"] not in ("continent", "world") and m.get("continent") is not None and m.get("rect") and m["id"] != 2665]
    ids = sorted(e for e in NAME if e not in WORLD and ((OUT / f"s{e}").exists() or (OUT / f"w{e}").exists())); jobs += [("i", d) for d in ids]
    with ProcessPoolExecutor(7) as ex: idx = [e for l in ex.map(job, jobs) for e in l]
    seen = {e["id"] for e in idx if e["config"].startswith("dungeons")}; none = [{"id": i, "name": n, "why": f"the same place as {TWIN[i]}, {NAME[TWIN[i]]}"} if i in TWIN else {"id": i, "name": n, "why": "no picture: the game's files of it are locked, missing or empty"} for i, n in NAME.items() if i not in seen and i not in WORLD]
    none += [{"id": w["map"], "name": w["name"], "why": "no picture: this client does not have the map yet"} for w in F["wings"] if w["map"] not in NAME]
    how = {"axes": "world_x grows north, world_y grows west, as in the game; u = 17066.67 - world_y grows east, v = 17066.67 - world_x grows south; all in yards", "pixel": "px = (u - origin.u) / yards_per_pixel, py = (v - origin.v) / yards_per_pixel", "percent": "x, y: percent of the picture, for zones the coordinates players use"}
    dump = lambda f, o: (TO / f).write_text(json.dumps(o, ensure_ascii=False, indent=1)); dump("index.json", {"how": how, "maps": idx, "not_drawn": none})
    files = {}; [files.setdefault(e["id"], []).append(e["config"]) for e in idx if e["config"].startswith("dungeons")]
    bs = []
    for d in sorted(set(BOSS) | set(MISS)):
        if d == 13: continue
        got = {}; [got.setdefault(b["name"], []).append({"config": c, **{k: b[k] for k in ("px", "py", "level", "level_from") if k in b}}) for c in files.get(d, []) for b in json.loads((TO / c).read_text())["bosses"] if b.get("on_this_level", True)]
        w = [w for w in F["wings"] if w["map"] == d]; bs.append({"id": d, "name": NAME.get(d) or w[0]["name"], "kind": KIND.get(d, "dungeon"), "doors_in_world": [x for x in F["doors"] if d in x["maps"]], "bosses": [{**place(b), "on": got.get(b["name"], [])} for b in BOSS.get(d, [])], "without_a_place": MISS.get(d, [])})
    dump("bosses.json", {"how": how, "dungeons": bs}); fix = lambda p: {**{k: v for k, v in p.items() if k not in ("x", "y")}, "world_x": p["x"], "world_y": p["y"]}
    dump("transport.json", {"how": how, "sides": "A Alliance, H Horde, AH both", "innkeepers": [fix(n) for n in INNS], "flight_masters": [fix(n) for n in F["flight_masters"]], "flights": F["flights"], **{t: [{**l, "stops": [fix(s) for s in l["stops"]]} for l in F["lines"] if l["kind"] == k] for t, k in (("boats", "ship"), ("zeppelins", "zeppelin"), ("trams", "tram"), ("lifts", "lift"))}, "portals": [{**p, "from": fix(p["from"]), "to": fix(p["to"])} for p in F["portals"]], "dungeon_doors": [fix(d) for d in F["doors"]]})
    from PIL import ImageDraw; Image.MAX_IMAGE_PIXELS = None
    for k in ("zones", "dungeons"):                                  # all of them at a glance
        l = [e for e in idx if e["config"].startswith(k)]; n = 8; S = Image.new("L", (n * 250, -(-len(l) // n) * 215), 255); d = ImageDraw.Draw(S)
        for i, e in enumerate(l): im = Image.open(TO / e["file"]).convert("L"); im.thumbnail((244, 196), Image.BOX); S.paste(im, (i % n * 250, i // n * 215 + 14)); d.text((i % n * 250, i // n * 215), Path(e["file"]).stem[:40], fill=0)
        S.save(TO / f"_{k}.png", optimize=True)
    print(len(idx), "pictures;", sum(e["config"].startswith("zones") for e in idx), "zones and cities;", len(seen), "instances; bosses placed", sum(len(b["bosses"]) for b in bs), "of them on a picture", sum(bool(x["on"]) for b in bs for x in b["bosses"])); print("no picture:", "; ".join(f"{e['id']} {e['name']}" for e in none)); print("off the pictures:", "; ".join(f"{b['id']} {x['name']}" for b in bs for x in b["bosses"] if not x["on"] and b["id"] in seen))
