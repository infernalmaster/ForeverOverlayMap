# /// script
# requires-python = ">=3.10"
# dependencies = ["pillow>=10.1", "numpy", "scipy"]
# ///
"""The squares of ground.mjs drawn and laid on one sheet of the world, a yard a pixel (u east, v south from the corner of the game's square).

    uv run sheet.py <out> <world>          -> <out>/w<world>/{ink,shut}.raw and sheet.json, then the trees over them
    uv run sheet.py <out> <world> kinds    -> kinds.raw only, what each yard is (KINDS, a bit each), for zoom.py
    uv run sheet.py <out> <world> bare     -> bare.raw, the sheet without its trees, and trees-1.json, the numbers (in prep.json) of those the sheet shows; checks that both together are ink.raw
"""
import json, sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
import numpy as np
from PIL import Image
from scipy import ndimage as nd
from signs import SIGNS, sign
from cities import city_ground
ID = sys.argv[2]; DIR = Path(sys.argv[1]) / f"w{ID}"; B, P, CORE = 1600 / 3, 1024, 4; YD = B / P; SIDE = (CORE + 1) * P
prep = json.loads((DIR / "prep.json").read_text()); bx = [b % 64 for b in prep["blocks"]]; by = [b >> 6 for b in prep["blocks"]]
U0, V0, U1, V1 = int(min(bx) * B), int(min(by) * B), int((max(bx) + 1) * B) + 1, int((max(by) + 1) * B) + 1; SHAPE = (V1 - V0, U1 - U0)
KINDS = ("wet", "road", "house", "cliff", "void", "prop"); ONLY = sys.argv[3:] == ["kinds"]; BARE = sys.argv[3:] == ["bare"]
nav = None
if prep["nav"]:
    nav = np.fromfile(DIR / "nav.raw", "f4").reshape(-1, 5); nav = nav[nav[:, 4] >= 21, :2]
far = nd.distance_transform_edt
def big(a, k): l, c = nd.label(a, np.ones((3, 3))); return a & (np.bincount(l.ravel(), minlength=c + 1) >= k)[l]
edge = lambda a: a & ~nd.binary_erosion(a, border_value=1)
opened = lambda a, r: far(~(far(a) > r)) <= r
closed = lambda a, r: ~opened(~a, r)
def draw(name):
    cx, cy = map(int, name.split("-")); fl = np.fromfile(DIR / f"{name}.raw", "u1").reshape(SIDE, SIDE); u0, v0 = (cx - .5) * B, (cy - .5) * B
    a, b = int(np.ceil(u0)) + 1, int(np.ceil(v0)) + 1; n = int(SIDE * YD) - 3; vv, uu = np.arange(b, b + n), np.arange(a, a + n)
    ry, rx = (vv + .5 - v0) / YD - .5, (uu + .5 - u0) / YD - .5; S = 1 / YD
    def at(f, y, x):                                               # straight lines both ways, as map_coordinates' first order, a row at a time
        i, j = np.floor(y).astype(int), np.floor(x).astype(int); p, r = (y - i)[:, None].astype("f4"), (x - j)[None].astype("f4"); t, w = f[i], f[np.minimum(i + 1, f.shape[0] - 1)]; k = np.minimum(j + 1, f.shape[1] - 1)
        return (t[:, j] * (1 - r) + t[:, k] * r) * (1 - p) + (w[:, j] * (1 - r) + w[:, k] * r) * p
    q = lambda f, s=.42: at(nd.gaussian_filter(f.astype("f4"), s * S), ry, rx)
    has = lambda k: (fl & k) > 0
    none, built = has(128), has(1); l, k = nd.label(built)
    if k: sky = np.bincount(l.ravel(), has(2).ravel(), k + 1) > .5 * np.bincount(l.ravel(), minlength=k + 1); sky[0] = False; built &= ~sky[l]
    void = none & ~built & (ID not in ("0", "1"))
    if ID == "2991" and void.any():                                 # a column of ground pulled up from under the isle, 7 yards wide, is a slip of the game's, not land
        land = opened(~void, 12) | built; l, k = nd.label(land); wide = np.bincount(l.ravel(), ((far(land) > 24) | built).ravel(), k + 1) > 0; void |= ~(land & wide[l]) & ~built
    wet = has(4) | (none & ~built & ~void)      # no ground at all is the open sea
    wa = q(wet) > .5; bu = (q(built) > .5) & ~wa; street = closed((q(has(32) & built) > .5) & bu, 1.2) if bu.any() else bu; ho = opened(closed(bu & ~street, 1), 1) if bu.any() else bu
    road = q(has(8), 1.3) > .42
    if has(16).any():
        t = q(has(16), 2.2) > .2; on = np.zeros((n, n), bool); r = 4
        for u, v in nav[(nav[:, 0] > a - r) & (nav[:, 0] < a + n + r) & (nav[:, 1] > b - r) & (nav[:, 1] < b + n + r)]: i, j = int(v) - b, int(u) - a; on[max(0, i - r):max(0, i + r), max(0, j - r):max(0, j + r)] = True
        l, k = nd.label(t, np.ones((3, 3))); c = np.bincount(l.ravel(), minlength=k + 1); road |= t & ((c > 1500) & (np.bincount(l.ravel(), on.ravel(), k + 1) > .2 * c))[l]
    road = big(closed(road, 2), 60) & ~wa & ~bu if road.any() else road
    g = np.fromfile(DIR / f"{name}.h", "f4").reshape((CORE + 1) * 128 + 1, -1); g = np.where(np.isnan(g), np.nanmedian(g) if (~np.isnan(g)).any() else 0, g); ss = S / 8
    z = at(g, (vv + .5 - v0) / YD / 8, (uu + .5 - u0) / YD / 8); gy, gx = np.gradient(nd.gaussian_filter(z, .5)); cliff = (np.hypot(gx, gy) > np.tan(np.radians(50))) & ~(q(none) > .3)
    prop = big(q(has(64), .35) > .28, 3); xx, yy = uu[None], vv[:, None]
    vd = q(void) > .5
    ink = cliff & ((xx + yy) % 3 == 0) & ~nd.binary_dilation(road | bu); ink |= edge(road) | prop | (edge(bu) & street & ~nd.binary_dilation(wa | road, iterations=2) & ((xx + yy) % 2 == 0))
    ink |= ho & ~(nd.binary_erosion(ho, np.ones((3, 3))) & ((xx // 2 + yy // 2) % 2 == 0))
    ink = np.where(wa & ~prop, (yy % 5 == 0) & ((xx + (yy // 5 % 2) * 5) % 10 < 5) | edge(wa), ink); ink = np.where(vd, ((xx + yy) % 6 == 0) & (yy % 2 == 0) | edge(vd), ink)
    shut = road | ho | wa | vd
    c0, c1, d0, d1 = int(cx * B), int((cx + CORE) * B), int(cy * B), int((cy + CORE) * B); c1, d1 = min(c1, U1), min(d1, V1); s = np.s_[d0 - b:d1 - b, c0 - a:c1 - a]; o = np.s_[d0 - V0:d1 - V0, c0 - U0:c1 - U0]
    if ONLY: ink = shut = None; np.memmap(DIR / "kinds.raw", "u1", "r+", shape=SHAPE)[o] = sum(m[s].astype("u1") << i for i, m in enumerate((wa, road, ho, cliff & ~nd.binary_dilation(road | bu), vd, prop))) + np.uint8(128); return name
    for f, m in (("bare", ink),) if BARE else (("ink", ink), ("shut", shut)): np.memmap(DIR / f"{f}.raw", "u1", "r+", shape=SHAPE)[o] = m[s]
    return name
def trees(ink=None):
    if ink is None: ink = np.memmap(DIR / "ink.raw", "u1", "r+", shape=SHAPE)
    shown = []; shut = np.memmap(DIR / "shut.raw", "u1", "r", shape=SHAPE); taken = np.zeros(SHAPE, bool); n = [0, 0, 0]; city = city_ground(DIR.parent, ID)
    signs = {1: [sign(s) for s in SIGNS["pine-line"][1:]], 2: [sign(s) for s in SIGNS["crown-line"][1:]]}
    for i, (u, v, tall, kind) in sorted(enumerate(prep["trees"]), key=lambda t: -t[1][2]):
        if city(u, v): continue
        s = signs[kind][0 if tall > (8 if kind == 1 else 20) else 1]; h, w = s.shape; a, b = round(u) - U0 - w // 2, round(v) - V0 - h // 2
        if a < 1 or b < 1 or a + w >= SHAPE[1] or b + h >= SHAPE[0]: continue
        k = s != "."
        if taken[b:b + h, a:a + w].any() or (shut[b - 1:b + h + 1, a - 1:a + w + 1] > 0).any() and (nd.binary_dilation(shut[b - 1:b + h + 1, a - 1:a + w + 1] > 0)[1:-1, 1:-1] & k).any(): continue
        o = ink[b:b + h, a:a + w]; o[s == "#"] = 1; o[s == "o"] = 0; taken[b - 1:b + h + 1, a - 1:a + w + 1] = True; n[kind] += 1; shown.append(i)
    print(ID, "firs", n[1], "leafy", n[2], "of", len(prep["trees"])); return shown
if __name__ == "__main__":
    names = sorted(f.stem for f in DIR.glob("*-*.raw")); sheet = SHAPE[0] * SHAPE[1]
    if ONLY:
        np.memmap(DIR / "kinds.raw", "u1", "w+", shape=SHAPE)[:] = 0                  # 128 marks a yard that some square covers
        with ProcessPoolExecutor(7) as ex: print(ID, "kinds", len(list(ex.map(draw, names)))); sys.exit()
    if BARE:
        np.memmap(DIR / "bare.raw", "u1", "w+", shape=SHAPE)[:] = 0
        with ProcessPoolExecutor(7) as ex: list(ex.map(draw, names))
        a = np.fromfile(DIR / "bare.raw", "u1").reshape(SHAPE); (DIR / "trees-1.json").write_text(json.dumps(trees(a))); print(ID, "bare; with the trees it is", "the sheet" if np.array_equal(a, np.memmap(DIR / "ink.raw", "u1", "r", shape=SHAPE)) else "NOT THE SHEET", flush=True); sys.exit()
    np.memmap(DIR / "ink.raw", "u1", "w+", shape=SHAPE)[:] = 0; np.memmap(DIR / "shut.raw", "u1", "w+", shape=SHAPE)[:] = 0
    with ProcessPoolExecutor(7) as ex: done = list(ex.map(draw, names))
    trees(); (DIR / "sheet.json").write_text(json.dumps({"u": U0, "v": V0, "w": SHAPE[1], "h": SHAPE[0]})); print(ID, "sheet", SHAPE[::-1], "squares", len(done))
