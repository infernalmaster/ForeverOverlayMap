# /// script
# requires-python = ">=3.10"
# dependencies = ["pillow>=10.1", "numpy", "pyoxipng"]
# ///
"""The tiles made smaller, the last step after overlay_tiles.py and overlay_dungeons.py:

    uv run overlay_pack.py <Tiles> <new Tiles> [how many, picked at random, for a trial] [level of oxipng, 2]

8 shades of alpha and of white (at the strengths used 16 look the same), and a palette in place of RGBA.
The game (1.60.1, seen 2026-12-28) shows a palette of 4 bits as a green square, and in place of grey with alpha what was in its memory before.
Each file is read again and compared before it is kept.
"""
import collections, io, os, random, struct, sys, time, zlib
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
import numpy as np, oxipng
from PIL import Image
STEPS, READS = 8, {(8, 3), (8, 6)}                                     # bits, kind: palette, RGBA
SRC, TO = Path(sys.argv[1]), Path(sys.argv[2]); LEVEL = int(sys.argv[4]) if len(sys.argv) > 4 else 2
def one(name):
    a = np.asarray(Image.open(SRC / name).convert("RGBA")); f = lambda c: (np.rint(c / 255 * (STEPS - 1)) * 255 / (STEPS - 1) + .5).astype("u1")
    A = f(a[..., 3]); G = np.where(A > 0, f(a[..., 0]), 0).astype("u1"); q = np.dstack([G, G, G, A]); b = io.BytesIO(); Image.fromarray(q).save(b, "PNG"); was = b.getvalue()
    keep = dict(level=LEVEL, strip=oxipng.StripChunks.all(), interlace=None, bit_depth_reduction=False); best = oxipng.optimize_from_memory(was, **keep)
    if (best[24], best[25]) not in READS or best[28]:                  # then a palette made here, at most 64 colours, for Pillow and oxipng choose fewer bits or grey
        c, at = np.unique(q.reshape(-1, 4), axis=0, return_inverse=True); at = at.reshape(A.shape).astype("u1"); h, w = A.shape; part = lambda k, d: struct.pack(">I", len(d)) + k + d + struct.pack(">I", zlib.crc32(k + d))
        best = b"\x89PNG\r\n\x1a\n" + part(b"IHDR", struct.pack(">2I5B", w, h, 8, 3, 0, 0, 0)) + part(b"PLTE", c[:, :3].astype("u1").tobytes()) + part(b"tRNS", c[:, 3].astype("u1").tobytes()) + part(b"IDAT", zlib.compress(np.c_[np.zeros(h, "u1"), at].tobytes(), 9)) + part(b"IEND", b"")
    assert (best[24], best[25]) in READS and not best[28], name
    assert (np.asarray(Image.open(io.BytesIO(best)).convert("RGBA")) == q).all(), name
    o = TO / name; o.parent.mkdir(parents=True, exist_ok=True); o.write_bytes(best); return (SRC / name).stat().st_size, len(best), best[25]
if __name__ == "__main__":
    t = time.time(); names = sorted(str((Path(d) / f).relative_to(SRC)) for d, _, x in os.walk(SRC) for f in x if f.endswith(".png"))
    if len(sys.argv) > 3 and int(sys.argv[3]): names = random.Random(1).sample(names, int(sys.argv[3]))
    with ProcessPoolExecutor(os.cpu_count() - 2) as ex: R = list(ex.map(one, names, chunksize=64))
    print(len(R), "tiles,", round(sum(r[0] for r in R) / 1e6, 1), "MB ->", round(sum(r[1] for r in R) / 1e6, 1), "MB, kinds", dict(collections.Counter(r[2] for r in R)), f"{time.time() - t:.0f} s")
