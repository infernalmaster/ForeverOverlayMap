# /// script
# requires-python = ">=3.10"
# dependencies = ["pillow>=10.1", "numpy", "scipy"]
# ///
"""The storeys of storeys.mjs drawn plain: floor white, one thick black wall, liquid dashed, the rock hatched; where another storey begins, dots.

    uv run storey.py <out> atlas - .5 <id> ...       -> <out>/s<id>/<part>-<level>{,@1,@2}.png for atlas.py and pack.py, a pixel .5, 1 and 2 yards; the size goes in <part>.json ("px")
    uv run storey.py <out> <pictures> <font.ttf> <yards a pixel> <id> ...     -> pictures with names, to look at
"""
import json, sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage as nd
OUT, TO, FONT, YDS = Path(sys.argv[1]), Path(sys.argv[2]), ImageFont.truetype(sys.argv[3], 12) if sys.argv[2] != "atlas" else None, float(sys.argv[4]); far = nd.distance_transform_edt
def big(a, k): l, c = nd.label(a); return a & (np.bincount(l.ravel(), minlength=c + 1) >= k)[l]
def shrink(m, k): h, w = m.shape; return m[:h // k * k, :w // k * k].reshape(h // k, k, w // k, k).mean((1, 3))
WALL, DROP = 3, 3.                                                  # pixels of a wall; yards of a ledge worth a line
def load(f, l, m, e, t):
    a = np.fromfile(f.with_name(f"{f.stem}-{l}.{e}"), t).reshape(m["h"], m["w"])
    if m["id"] == "city1455" and l == 1 and e in ("y", "liq"):       # Ironforge's round trench: two pieces of its grating are not among the floors, and the lava 60 yards under them would lie open
        r = lambda x: np.fromfile(f.with_name(f"{f.stem}-{l}.{x}"), "f4").reshape(m["h"], m["w"]); hole = big(np.isnan(r("y")) & (r("liq") < 430), int(150 / m["yd"] ** 2)); a = np.where(hole, 483.6 if e == "y" else np.nan, a).astype(t)
    return a
def plain(f, m, l):
    yd = m["yd"]; K = 1 / yd; y, q = load(f, l, m, "y", "f4"), load(f, l, m, "liq", "f4"); fl = ~np.isnan(y); wet = ~np.isnan(q) & ~fl; H = np.where(fl, y, 0)
    grow = lambda a, r: far(~a) <= r * K; thin = lambda a, r: far(np.pad(a, 1))[1:-1, 1:-1] > r * K
    gap = load(f, l, m, "gap", "u1") > 0; step = gap & thin(grow(fl, 1.7), 1.7) & ~fl; near = load(f, l, m, "near", "f4"); H = np.where(step, near, H); fl |= step; raw = fl.copy()
    fl = thin(grow(fl, .8), .8) & ~wet; fl = big(thin(grow(thin(fl, .8), .8), 0), int(60 * K * K)); wet = big(grow(thin(wet, 1.5), 1.5) & ~fl, int(150 * K * K))
    room = fl | wet; fill = ~big(~room, int(14 * K * K)); fl |= fill & ~wet                   # pillars' crumbs
    # a drop one cannot step down, if it is long: a line
    led = np.zeros(fl.shape, bool); ok = raw
    for ax in (0, 1): d = np.abs(np.diff(H, axis=ax)) > DROP; a = ok & np.roll(ok, -1, ax); s = tuple(slice(0, -1) if i == ax else slice(None) for i in (0, 1)); led[s] |= d & a[s]
    lab, n = nd.label(led, np.ones((3, 3))); keep = np.zeros(n + 1, bool)
    for i, o in enumerate(nd.find_objects(lab), 1): keep[i] = np.hypot(o[0].stop - o[0].start, o[1].stop - o[1].start) > 10 * K
    if m["id"].startswith("city"):                                  # a loft over a shop with no way to it here
        part, c_n = nd.label(fl | wet); size = np.bincount(part.ravel(), minlength=c_n + 1) * yd * yd; mid = np.median(y[fl & ~np.isnan(y)])
        for i, o in enumerate(nd.find_objects(part), 1):
            c = part[o] == i
            if size[i] < 700 and (l == m["main"]) and abs(np.nanmedian(np.where(c, y[o], np.nan)) - mid) > 4: fl[o] &= ~c
    k = round(YDS / yd); S = lambda a: shrink(a.astype("f4"), k); F, W = S(fl) > .5, S(wet) > .5; W &= ~F
    other = np.zeros(F.shape, bool)
    for o in m["levels"]:
        if o != l: other |= S(~np.isnan(load(f, o, m, "y", "f4"))) > .5
    room = F | W; wall = ~room & (far(~room) <= WALL); X, V = np.arange(F.shape[1])[None], np.arange(F.shape[0])[:, None]
    ink = wall | (S(keep[lab]) > .12) & F
    # an open end: the floor goes on in another storey at the same height
    ink = np.where(W, (V % 5 == 0) & ((X + (V // 5 % 2) * 5) % 10 < 5) | nd.binary_dilation(F) & W, ink); void = ~room & ~wall
    m['white'] = room; ink |= void & np.where(other, ((X + V) % 4 == 0) & (V % 2 == 0), (X + V) % 6 == 0); return ink
def words(im, m, l, white):
    d = ImageDraw.Draw(im); d.fontmode = "1"; used = []
    deep = far(white)                                              # a name goes to the nearest floor with some room round it
    for n in sorted((n for n in m["names"] if n["level"] == l), key=lambda n: -n["area"]):
        s = n["name"].split(); t = [n["name"]] if len(n["name"]) < 14 or len(s) < 2 else [" ".join(s[:(len(s) + 1) // 2]), " ".join(s[(len(s) + 1) // 2:])]; w = max(len(a) for a in t) * 6; px, py = (n["u"] - m["u"]) / YDS, (n["v"] - m["v"]) / YDS; Y, X = np.ogrid[:white.shape[0], :white.shape[1]]; c = np.hypot(X - px, Y - py) + 5 * np.maximum(0, min(w / 2, 24) - deep); py, px = np.unravel_index(c.argmin(), c.shape); x, y = px - w / 2, py - 6 * len(t); b = (x, y, x + w, y + 12 * len(t))
        if any(b[0] < o[2] and o[0] < b[2] and b[1] < o[3] and o[1] < b[3] for o in used): continue
        used.append(b); [d.text((x + (w - len(a) * 6) / 2, y + 12 * i), a, 0, font=FONT, stroke_width=2, stroke_fill=1) for i, a in enumerate(t)]; [d.text((x + (w - len(a) * 6) / 2, y + 12 * i), a, 0, font=FONT) for i, a in enumerate(t)]
    return im
def floors(m):                                                        # a storey as large as the whole place is the roof of thorns over it; scraps are none
    ok = [(l, a) for l, a in zip(m["levels"], m["area"]) if a >= 60 and (l == 0 or a < .8 * m["w"] * m["h"] * m["yd"] ** 2)]; m["levels"], m["area"] = [l for l, _ in ok], [a for _, a in ok]; m["main"] = m["levels"][int(np.argmax(m["area"]))] if ok else 0; return m
def one(job):
    f, l, zs = job; global YDS, WALL; m = floors(json.loads(f.read_text())); px = None
    for z in zs: YDS = z; WALL = 2 if z == 2 else 3; ink = plain(f, m, l); px = px or ink.shape[::-1]; Image.fromarray(~ink).save(f.with_name(f"{f.stem}-{l}" + ("" if z == .5 else f"@{z:g}") + ".png"), optimize=True)
    return f, l, px
if __name__ == "__main__":
    if sys.argv[2] == "atlas":
        fs = [f for i in sys.argv[5:] for f in sorted((OUT / f"s{i}").glob("*.json"))]; jobs = [(f, l, (.5, 1, 2)) for f in fs for l in floors(json.loads(f.read_text()))["levels"]]
        with ProcessPoolExecutor(8) as ex: done = list(ex.map(one, jobs))
        for f, _, px in done: m = json.loads(f.read_text()); m["px"] = [int(p) for p in px]; f.write_text(json.dumps(m))
        print(len(done), "floors"); sys.exit()
    TO.mkdir(parents=True, exist_ok=True)
    for i in sys.argv[5:]:
        for f in sorted((OUT / f"s{i}").glob("*.json")):
            m = floors(json.loads(f.read_text()))
            for l, a in zip(m["levels"], m["area"]):
                if a < 1000: continue
                im = words(Image.fromarray(~plain(f, m, l)), m, l, m['white']); im.save(TO / f"{i}-{f.stem}-{l}.png"); print(i, f.stem, l, im.size, a, flush=True)
