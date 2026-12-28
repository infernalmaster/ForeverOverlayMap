"""The icons of the addon: outlines drawn after the game's own pictures (icons_peek.mjs takes those out).
uv run -q --with resvg-py --with pillow python icons.py <peeked> <screens> <picture>  -> a sheet to choose from"""
import sys, io, pathlib
import resvg_py
from PIL import Image, ImageDraw, ImageFont
# name: (what it is, the game's picture, colour, outlines - filled faintly, lines inside); 128 units a side
ICONS = {
 "inn": ("Inn", "crosshair_innkeeper", (150, 215, 255), "M66 9 L109 9 L119 22 L119 48 L104 78 L94 91 L71 102 L54 119 L26 119 L8 99 L12 60 L32 36 L46 22 Z", "M31 66 C48 77 70 72 82 56 C95 39 92 21 75 20 C58 19 40 36 45 46 C50 54 64 48 63 38"),
 "flight": ("Flight master", "crosshair_taxi", (190, 225, 255), "M78 34 L62 35 C46 37 33 39 34 45 C40 50 43 58 44 66 L49 69 L40 81 C24 84 16 93 17 111 C19 118 26 120 34 119 C50 118 60 113 66 110 L78 97 L85 101 L98 96 L101 82 L95 64 L78 65 L72 76 L59 53 Z M59 53 L84 34 L118 15 C118 24 114 29 108 33 L114 34 C111 42 106 45 100 46 L107 47 C104 54 98 57 92 57 L98 60 C93 65 86 64 78 65 L72 76 Z", "M18 107 C46 109 64 94 80 87 L100 82"),
 "bank": ("Bank", "crosshair_lootall", (255, 220, 130), "M46 57 C34 66 25 78 25 88 C25 98 36 105 49 106 C46 92 54 80 66 74 L56 68 L60 44 Z M97 40 L112 55 C123 66 122 82 113 89 L104 94 C104 85 98 78 92 73 L78 62 L79 40 Z M44 53 L27 50 C28 44 32 39 39 36 L39 32 C46 25 54 26 61 31 L60 44 Z M79 39 L70 33 C78 29 86 23 95 17 L97 38 Z M66 74 C54 80 48 88 48 98 C48 111 60 119 75 119 C92 119 104 108 104 95 C104 86 98 79 92 73 L79 64 Z M66 73 C58 72 54 69 56 64 L62 58 L58 54 C62 47 70 43 79 44 L79 64 Z", ""),
 "auction": ("Auction house", "auctioneer", (255, 210, 90), "M24 34 C24 12 104 12 104 34 L104 94 C104 116 24 116 24 94 Z", "M24 34 C24 56 104 56 104 34 M24 54 C24 76 104 76 104 54 M24 74 C24 96 104 96 104 74"),
 "mail": ("Mailbox", "crosshair_mail", (255, 240, 205), "M13 34 L115 34 L115 98 L13 98 Z", "M13 34 L52 62 M115 34 L76 62 M13 98 L50 72 M115 98 L78 72 M78 67 A14 14 0 1 0 50 67 A14 14 0 1 0 78 67"),
 "vendor": ("Vendor", "crosshair_buy", (240, 205, 150), "M48 56 C36 66 26 80 26 94 C26 113 46 121 68 121 C92 121 111 113 111 93 C111 79 101 66 90 56 Z M48 56 C46 44 36 37 33 23 L53 28 L68 13 L84 26 L105 19 C103 36 94 44 90 56 Z", "M42 57 L96 57 M60 73 L55 88 M80 73 L85 86"),
 "repair": ("Repair", "crosshair_repairnpc", (215, 225, 235), "M8 40 L40 40 L40 28 L118 28 L118 46 C98 48 86 58 86 74 L102 92 L102 106 L30 106 L30 92 L48 74 C48 64 22 62 8 40 Z", "M40 40 L40 56 M48 76 L86 76"),
 "stable": ("Stable", "crosshair_stablemaster", (215, 215, 215), "M66 83 L83 98 C83 109 74 114 64 113 C36 104 12 80 12 54 C12 28 30 12 56 12 C76 12 88 22 98 40 L112 58 C116 68 110 82 100 84 L85 67 C74 52 68 38 56 38 C42 38 36 50 40 62 C44 72 56 77 66 83 Z", "M85 67 L106 50 M50 107 L66 83 M34 33 h.1 M68 26 h.1 M26 62 h.1 M42 86 h.1"),
 "class": ("Class trainer", "crosshair_trainer", (205, 175, 255), "M115 21 L66 38 L55 35 L10 92 C6 104 12 113 20 113 L84 120 L122 58 L112 50 L118 29 Z", "M66 38 L27 92 L76 91 L115 24 M27 92 C18 92 16 104 22 112 M76 91 L84 120"),
 "profession": ("Profession trainer", "crosshair_workorders", (245, 215, 160), "M48 10 C70 13 95 11 115 10 C122 13 124 22 126 30 L112 32 C112 45 118 60 118 80 C118 100 108 115 94 125 L30 96 C22 86 21 72 26 65 C31 58 40 59 46 63 C41 46 33 35 37 22 C39 14 42 10 48 10 Z", "M112 32 C106 24 108 14 115 10 M46 63 L96 83 C106 89 102 104 90 100 M52 30 L94 32 M56 47 L99 50"),
 "food": ("Food and drink", "track-136457", (255, 215, 160), "M64 30 C38 34 12 60 11 84 C18 101 40 110 64 110 Z M64 20 L113 20 L110 110 L64 110 Z", "M64 54 L111 54 M28 64 L40 80 M44 48 L54 66"),
 "reagent": ("Reagents", "track-136464", (170, 235, 150), "M46 14 L88 14 L104 34 L102 84 L80 108 L40 112 L20 92 L22 40 Z", "M46 36 L76 38 L54 60 L74 68 L48 92"),
 "battle": ("Battlegrounds", "crosshair_pvp", (255, 170, 160), "M79 58 C105 52 125 70 124 92 C123 112 106 126 90 125 C76 124 65 114 62 97 C72 88 79 76 79 62 Z M54 14 C46 23 36 26 26 26 L26 60 C26 80 38 95 53 104 C68 95 80 80 80 60 L80 26 C70 26 62 23 54 14 Z", "M53 32 L53 86 M94 92 h.1"),
 "dungeon": ("Dungeon", "dungeon", (130, 235, 225), "M64 12 C96 12 116 36 116 64 C116 94 92 116 64 116 C34 116 12 94 12 64 C12 34 34 12 64 12 Z", "M64 12 C98 34 96 74 66 82 M116 64 C94 98 54 96 46 66 M64 116 C30 94 32 54 62 46 M12 64 C34 30 74 32 82 62"),
 "portal": ("Portal", "portalblue", (150, 190, 255), "M22 112 L30 60 C34 6 94 6 98 60 L106 112 Z", "M42 112 L46 62 C50 32 78 32 82 62 L86 112 M64 62 C76 66 74 84 62 84"),
 "lift": ("Lift", "poi-door-up", (225, 215, 195), "M24 114 L24 56 C24 2 104 2 104 56 L104 114 Z", "M64 32 L64 98 M48 47 L64 31 L80 47 M48 83 L64 99 L80 83"),
 "tram": ("Tram", None, (225, 215, 195), "M30 22 C40 12 88 12 98 22 L104 88 L24 88 Z", "M36 34 L92 34 L95 60 L33 60 Z M44 74 h.1 M84 74 h.1 M40 88 L26 114 M88 88 L102 114 M33 102 L95 102"),
 "boat": ("Boat", None, (190, 220, 245), "M12 84 L116 84 L98 112 L30 112 Z M60 14 L60 74 L22 74 C44 58 54 38 60 14 Z M70 24 C90 36 102 54 106 74 L70 74 Z", "M65 10 L65 84"),
 "zeppelin": ("Zeppelin", None, (245, 210, 170), "M8 48 C8 14 104 14 112 48 C104 82 8 82 8 48 Z M42 88 L86 88 L78 112 L50 112 Z", "M10 48 L111 48 M48 74 L48 88 M80 74 L80 88 M98 30 L120 16 L120 80 L98 66"),
 "boss": ("Boss", None, (255, 150, 130), "M64 12 C98 12 114 34 114 60 C114 76 106 84 94 90 L94 114 L34 114 L34 90 C22 84 14 76 14 60 C14 34 30 12 64 12 Z", "M44 52 A9 9 0 1 0 44 70 A9 9 0 1 0 44 52 M84 52 A9 9 0 1 0 84 70 A9 9 0 1 0 84 52 M64 76 L58 88 L70 88 Z M52 98 L52 114 M64 98 L64 114 M76 98 L76 114"),
 "waypoint": ("Your waypoint", "Waypoint-MapPin-Tracked", (255, 214, 70), "M64 10 L118 64 L64 118 L10 64 Z", "M64 42 L86 64 L64 86 L42 64 Z"),
 "quest": ("Finished quest", "crosshair_questturnin", (255, 214, 70), "M34 42 C32 -2 100 -2 98 40 C96 62 76 62 76 84 L52 84 C52 56 72 54 72 40 C72 26 58 28 58 44 Z M64 94 A13 13 0 1 0 64 120 A13 13 0 1 0 64 94 Z", ""),
 "todo": ("Quest, not finished", "ui-questpoi-questnumber-supertracked", (255, 214, 70), "M64 12 A52 52 0 1 0 64 116 A52 52 0 1 0 64 12 Z", "M40 64 h.1 M64 64 h.1 M88 64 h.1"),
 "grave": ("Graveyard", "Navigation-Tombstone-Icon", (210, 215, 225), "M28 114 L28 50 C28 2 100 2 100 50 L100 114 Z", "M64 36 L64 84 M46 53 L82 53"),
}
# Art/pointer.tga, at the edge towards a goal: svg("M64 22 L108 100 L64 80 L20 100 Z", "", 64, fill=1, line=8, halo=1)
ARROWS = {"a": ("M64 14 L102 108 L64 86 L26 108 Z", 0), "b": ("M64 14 L102 108 L64 86 L26 108 Z", .35), "c": ("M64 14 L102 108 L64 86 L26 108 Z", .8), "d": ("M64 22 L100 90 M64 22 L28 90", 0)}
def svg(outer, inner, size, colour=(255, 255, 255), fill=.14, line=7, halo=.75):
    c = "rgb(%d,%d,%d)" % tuple(colour); st = 'fill="none" stroke-linejoin="round" stroke-linecap="round"'
    s = f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="-6 -6 140 140"><g opacity="{halo}"><path d="{outer} {inner}" {st} stroke="#000" stroke-width="{line + 6}"/></g>'
    for p in outer.split(" M"):                                       # one over another: a nearer thing hides the farther one's line only by its fill
        p = p if p.startswith("M") else "M" + p; s += f'<path d="{p}" fill="{c}" fill-opacity="{fill}" stroke="none"/>'
    s += f'<path d="{outer}" {st} stroke="{c}" stroke-width="{line}"/><path d="{inner or "M-50 -50"}" {st} stroke="{c}" stroke-width="{line * .8}"/></svg>'
    return Image.open(io.BytesIO(bytes(resvg_py.svg_to_bytes(svg_string=s)))).convert("RGBA")
def white(c, k=.6): return [int(v + (255 - v) * k) for v in c]
if __name__ == "__main__":
    P, S, OUT = map(pathlib.Path, sys.argv[1:4]); F = lambda n: ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial.ttf", n)
    def orig(n):
        for f in (P / f"sheet-{n}_128.png", P / f"sheet-{n}.png", P / f"{n}.png", P.parent / "ico" / f"{n}.png"):
            if f.exists(): return Image.open(f).convert("RGBA")
    CW, CH, C = 300, 185, 6; rows = -(-len(ICONS) // C); im = Image.new("RGB", (CW * C, 50 + rows * CH + 640), (62, 68, 80)); d = ImageDraw.Draw(im); d.text((20, 12), "Left: the game's picture, right: our outline", font=F(24), fill="white")
    for i, (k, (name, src, col, o, n)) in enumerate(ICONS.items()):
        x, y = i % C * CW, 50 + i // C * CH; g = src and orig(src)
        if g: b = g.getbbox(); g = g.crop(b); q = 110 / max(g.size); g = g.resize((round(g.width * q), round(g.height * q)), Image.LANCZOS); im.paste(g, (x + 75 - g.width // 2, y + 70 - g.height // 2), g)
        e = svg(o, n, 128, white(col)); im.paste(e, (x + 150, y + 6), e); d.text((x + 150, y + 142), f"{i + 1}. {name}", font=F(20), fill="white", anchor="ma")
    y = 50 + rows * CH + 10
    for shot, box, lab in (("121226_195505", (540, 100, 1440, 720), "on snow"), ("121326_004114", (1000, 330, 1900, 950), "in Ironforge")):
        bg = Image.open(S / f"WoWScrnShot_{shot}.jpg").convert("RGB").resize((2704, 1756)).crop(box); x0 = 0 if "195505" in shot else 900; db = ImageDraw.Draw(bg)
        for r, (lab2, kw) in enumerate((("A: white", dict(w=1, fill=.14)), ("B: tinted white", dict(w=.6, fill=.14)), ("C: coloured", dict(w=.1, fill=.2)), ("D: no fill", dict(w=.6, fill=0)))):
            kw = dict(kw); w = kw.pop("w"); db.text((14, 12 + r * 125), f"{lab2}, {lab}, true size", font=F(20), fill="white", stroke_width=2, stroke_fill="black")
            for i, (_, _, col, o, n) in enumerate(ICONS.values()): e = svg(o, n, 44, white(col, w), line=8, **kw); bg.paste(e, (14 + i * 48, 48 + r * 125), e)
        db.text((14, 520), "Arrow: 1 outline, 2 half clear, 3 nearly white, 4 corner", font=F(20), fill="white", stroke_width=2, stroke_fill="black")
        for i, (p, f) in enumerate(ARROWS.values()): e = svg(p, "", 56, (255, 255, 255), fill=f, line=8, halo=.5); bg.paste(e, (20 + i * 90, 552), e)
        im.paste(bg, (x0, y))
    im.save(OUT)
