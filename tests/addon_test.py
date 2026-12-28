"""Draws what addon_test.lua wrote over a screenshot of the game. addon_test.py <dump folder> <addon folder> <screens folder> <pictures folder>"""
import os, sys, pathlib, functools
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageEnhance
D, A, S, P = map(pathlib.Path, sys.argv[1:5]); W, H = int(os.getenv("SW", 2704)), int(os.getenv("SH", 1756))
@functools.lru_cache(900)
def tex(name):
    if name.startswith("game"):                # the game's own, taken out by tools/icons_peek.mjs to the folder ICONS
        n = name.split("\\")[3]; return Image.open(pathlib.Path(os.environ["ICONS"]) / (f"track-{n}.png" if n.isdigit() else f"sheet-{n}.png")).convert("RGBA")
    f = A.joinpath(*name.split("\\")[3:])
    return Image.open(f if f.suffix == ".png" else f.with_suffix(".blp") if f.with_suffix(".blp").exists() else f.with_suffix(".tga")).convert("RGBA")
font = functools.lru_cache(None)(lambda s: ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial.ttf", s))
def draw(dump, shot, without=()):
    im = Image.open(S / f"WoWScrnShot_{shot}.jpg").convert("RGB").resize((W, H)); mask = tex("a\\b\\c\\Art\\fade").split()[3].resize((W, H))
    rows = [l.rstrip("\n").split("\t") for l in open(D / f"{dump}.txt")]; rows = [r for r in rows if r[2].split(chr(92))[-1] not in without]; rows.sort(key=lambda r: float(r[0]))
    for r in rows:
        kind, name = r[1], r[2]; x, y, w, h, cr, cg, cb, a = map(float, r[3:11]); col = tuple(int(c * 255) for c in (cr, cg, cb))
        d = ImageDraw.Draw(im)
        if kind == "text":
            f = font(max(8, int(float(r[14])))); layer = Image.new("L", (W, H)); ImageDraw.Draw(layer).text((x + w / 2, y + h / 2), r[16], font=f, fill=int(255 * a), anchor="mm")
            shade = Image.new("L", (W, H)); ImageDraw.Draw(shade).text((x + w / 2, y + h / 2), r[16], font=f, fill=int(255 * a), anchor="mm", stroke_width=2)
            im.paste((0, 0, 0), None, shade); im.paste(col, None, layer); continue
        if kind != "tex":
            if kind.startswith("Button"): d.rectangle([x, y, x + w, y + h], fill=(60, 55, 50) if "-" in kind else (110, 20, 15), outline=(150, 130, 90)); d.text((x + w / 2, y + h / 2), r[16], font=font(17), fill=(255, 210, 0), anchor="mm")
            elif kind.startswith("Check"): d.rectangle([x + 6, y + 6, x + w - 6, y + h - 6], fill=(230, 190, 40) if "+" in kind else (20, 20, 20), outline=(180, 160, 120))
            else: t = x + w * float(r[15]); d.rectangle([t - 8, y, t + 8, y + h], fill=(210, 180, 90))
            continue
        if len(r) > 17 and r[17] and any(abs(p - q) > .01 for p, q in zip(map(float, r[17].split(",")), (x, y, x, y + h, x + w, y, x + w, y + h))):   # as the game draws it: two triangles
            v = np.array(list(map(float, r[17].split(",")))).reshape(4, 2); t = tex(name); tc = list(map(float, r[11].split(","))); tw, th = t.size; uv = np.array([(tc[0] * tw, tc[2] * th), (tc[0] * tw, tc[3] * th), (tc[1] * tw, tc[2] * th), (tc[1] * tw, tc[3] * th)])
            X0, Y0 = np.maximum(np.floor(v.min(0)).astype(int), 0); X1, Y1 = np.minimum(np.ceil(v.max(0)).astype(int), (W, H))
            if X1 <= X0 or Y1 <= Y0: continue
            for tri in ((0, 1, 2), (2, 1, 3)):
                m = np.linalg.lstsq(np.c_[v[list(tri)] - (X0, Y0), np.ones(3)], uv[list(tri)], rcond=None)[0].T; e = t.transform((X1 - X0, Y1 - Y0), Image.AFFINE, tuple(m.ravel()), Image.BILINEAR)
                gy, gx = np.mgrid[Y0:Y1, X0:X1] + .5; lam = np.stack([gx, gy, np.ones_like(gx)], -1) @ np.linalg.pinv(np.c_[v[list(tri)], np.ones(3)]); on = (lam > -1e-6).all(-1)
                n = np.asarray(e).astype(float); al = n[..., 3:] / 255 * a * on[..., None] * np.asarray(mask.crop((X0, Y0, X1, Y1)))[..., None] / 255
                b = np.asarray(im.crop((X0, Y0, X1, Y1))).astype(float); im.paste(Image.fromarray((b * (1 - al) + n[..., :3] * np.array([cr, cg, cb]) * al).clip(0, 255).astype("uint8")), (int(X0), int(Y0)))
            continue
        x0, y0, x1, y1 = x, y, x + w, y + h; X0, Y0, X1, Y1 = max(0, int(np.ceil(x0 - .5))), max(0, int(np.ceil(y0 - .5))), min(W, int(np.ceil(x1 - .5))), min(H, int(np.ceil(y1 - .5)))   # as a graphics card: the pixels whose middle is inside
        if X1 <= X0 or Y1 <= Y0: continue
        if name:
            t = tex(name); tc = list(map(float, r[11].split(",")))
            if float(r[12]): t = t.rotate(np.degrees(float(r[12])), Image.BICUBIC)
            tw, th = t.size; sx, sy = (tc[1] - tc[0]) * tw / w, (tc[3] - tc[2]) * th / h
            t = t.transform((X1 - X0, Y1 - Y0), Image.AFFINE, (sx, 0, tc[0] * tw + (X0 - x0) * sx, 0, sy, tc[2] * th + (Y0 - y0) * sy), Image.BILINEAR)
        else: t = Image.new("RGBA", (X1 - X0, Y1 - Y0), (255,) * 4)
        n = np.asarray(t).astype(float); al = n[..., 3:] / 255 * a
        if r[13] != "0": al = al * np.asarray(mask.crop((X0, Y0, X1, Y1)))[..., None] / 255
        b = np.asarray(im.crop((X0, Y0, X1, Y1))).astype(float); im.paste(Image.fromarray((b * (1 - al) + n[..., :3] * np.array([cr, cg, cb]) * al).clip(0, 255).astype("uint8")), (X0, Y0))
    return im
for a in sys.argv[5:]: draw(*a.split("=")).resize((1800, 1169), Image.LANCZOS).save(P / f"addon-{a.split('=')[0]}.png")
