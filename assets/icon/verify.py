#!/usr/bin/env python3
"""Checks the shipped icon PNGs and builds small-size review sheets.
usage: assets/icon/verify.py            (run after render.sh; needs Pillow and numpy)
Asserts (per file): RGB 1024x1024, ICC profile, four identical corners (full bleed), no pure black or white pixel,
the faint inner border present in the light icon and absent in dark and tinted. Prints contrast figures for the
design colours, for the border, and for the tile against four preview wallpapers.
Writes preview/review-sheet.png and preview/review-sheet-circle-mask.png (preview only, not shipped): each
appearance at 60, 120 and 180 px (180 px = a 60 pt icon on a 3x phone, the real home-screen size), masked with
an iOS-like squircle (n = 5 superellipse) or a plain r = 0.2237 rounded rectangle, on white, light-grey,
mid-grey and dark wallpapers. The wallpaper colours are preview-only.
"""
import os, sys
import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
ICONSET = os.path.join(HERE, "..", "..", "DyslexiaRead", "Resources", "Assets.xcassets", "AppIcon.appiconset")
FILES = {"light": "AppIcon.png", "dark": "AppIcon-Dark.png", "tinted": "AppIcon-Tinted.png"}

def lum(h):
    def ch(c):
        c /= 255
        return c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = (h >> 16) & 255, (h >> 8) & 255, h & 255
    return 0.2126 * ch(r) + 0.7152 * ch(g) + 0.0722 * ch(b)

def ratio(a, b):
    la, lb = lum(a), lum(b)
    hi, lo = max(la, lb), min(la, lb)
    return (hi + 0.05) / (lo + 0.05)

def check_png(name, path):
    im = Image.open(path)
    assert im.mode == "RGB", f"{name}: mode {im.mode}"
    assert im.size == (1024, 1024), f"{name}: size {im.size}"
    assert "icc_profile" in im.info, f"{name}: no ICC profile"
    colours = im.getcolors(1 << 24)
    assert colours is not None
    bad = [c for n, c in colours if c in ((0, 0, 0), (255, 255, 255))]
    assert not bad, f"{name}: contains pure black or white pixels"
    # corner pixel = ground colour, and the four corners must agree (full bleed)
    corners = {im.getpixel(p) for p in ((0, 0), (1023, 0), (0, 1023), (1023, 1023))}
    assert len(corners) == 1, f"{name}: corners differ {corners}"
    ring = im.getpixel((512, 44))     # centre of the top edge of the inner border (44 px in, 10 px wide)
    ground = next(iter(corners))
    if name == "AppIcon.png":
        assert ring == (0xE6, 0xDC, 0xC2), f"{name}: inner border missing, pixel (512,44) is {ring}"
    else:
        assert ring == ground, f"{name}: inner border should be off, pixel (512,44) is {ring}"
    lo = min(sum(c) / 3 for n, c in colours); hi = max(sum(c) / 3 for n, c in colours)
    print(f"ok {name}: RGB 1024x1024, ICC yes, ground #%02X%02X%02X, %d colours, mean-channel range %.0f..%.0f"
          % (*next(iter(corners)), len(colours), lo, hi))
    return next(iter(corners))

def hexof(rgb): return (rgb[0] << 16) | (rgb[1] << 8) | rgb[2]

def circle_mask(s):
    big = 4 * s
    m = Image.new("L", (big, big), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, big - 1, big - 1], radius=int(0.2237 * big), fill=255)
    return m.resize((s, s), Image.LANCZOS)

def squircle_mask(s, n=5.0):
    """n = 5 superellipse: a close stand-in for the iOS icon shape (agrees with the r = 229 smoothed corner to ~3 px at 1024)."""
    big = 4 * s
    y, x = np.mgrid[0:big, 0:big]
    u = (x + 0.5) / big * 2 - 1
    v = (y + 0.5) / big * 2 - 1
    m = ((np.abs(u) ** n + np.abs(v) ** n) <= 1).astype(np.uint8) * 255
    return Image.fromarray(m, "L").resize((s, s), Image.LANCZOS)

def main():
    grounds = {}
    for k, f in FILES.items():
        grounds[k] = check_png(f, os.path.join(ICONSET, f))
    # contrast of the design's own colours, sampled from the light master
    light = Image.open(os.path.join(ICONSET, FILES["light"]))
    ground = hexof(light.getpixel((5, 5)))
    band = hexof(light.getpixel((260, 480)))      # inside the band, left of the ink line
    ink = hexof(light.getpixel((350, 512)))       # centre of the ink line
    edge = hexof(light.getpixel((512, 44)))       # centre of the inner border, top edge
    print("light  ink on band %.1f:1, ink on ground %.1f:1, band on ground %.2f:1, border on ground %.2f:1" % (
        ratio(ink, band), ratio(ink, ground), ratio(band, ground), ratio(edge, ground)))
    print("light  colours: ground #%06X, band #%06X, ink #%06X, border #%06X" % (ground, band, ink, edge))
    dark = Image.open(os.path.join(ICONSET, FILES["dark"]))
    dg = hexof(dark.getpixel((5, 5))); db = hexof(dark.getpixel((260, 480))); di = hexof(dark.getpixel((350, 512)))
    print("dark   ink on band %.1f:1, ink on ground %.1f:1, band on ground %.2f:1 (no border)" % (ratio(di, db), ratio(di, dg), ratio(db, dg)))
    tint = Image.open(os.path.join(ICONSET, FILES["tinted"]))
    tg = hexof(tint.getpixel((5, 5))); tb = hexof(tint.getpixel((260, 480))); ti = hexof(tint.getpixel((350, 512)))
    print("tinted ink on band %.1f:1, ink on ground %.1f:1, band on ground %.2f:1 (no border); neutral grey: %s" % (
        ratio(ti, tb), ratio(ti, tg), ratio(tb, tg), all(tint.getpixel(p)[0] == tint.getpixel(p)[1] == tint.getpixel(p)[2] for p in ((5, 5), (260, 480), (350, 512)))))
    # tile edge against the wallpapers (WCAG ratio of the tile ground to the wallpaper; 1.0 = no edge at all)
    walls = [("white", (0xFF, 0xFF, 0xFF)), ("light grey", (0xF2, 0xF2, 0xF7)), ("mid grey", (0x8E, 0x8E, 0x8E)), ("dark", (0x1C, 0x1C, 0x1E))]
    for k, g in (("light", ground), ("dark", dg), ("tinted", tg)):
        print("%-6s tile ground vs wallpaper: " % k + ", ".join("%s %.2f:1" % (n, ratio(g, hexof(w))) for n, w in walls))
    # review sheets
    sizes = [60, 120, 180]
    pad = 24
    cellw = sum(sizes) + pad * (len(sizes) + 1)
    rowh = max(sizes) + pad * 2
    for out_name, mk in (("review-sheet.png", squircle_mask), ("review-sheet-circle-mask.png", circle_mask)):
        sheet = Image.new("RGB", (cellw * 3, rowh * len(walls)), walls[0][1])
        d = ImageDraw.Draw(sheet)
        for r, (_, w) in enumerate(walls):
            y0 = r * rowh
            d.rectangle([0, y0, sheet.width, y0 + rowh], fill=w)
            for c, k in enumerate(FILES):
                src = Image.open(os.path.join(ICONSET, FILES[k])).convert("RGB")
                x = c * cellw + pad
                for sz in sizes:
                    ic = src.resize((sz, sz), Image.LANCZOS)
                    sheet.paste(ic, (x, y0 + pad + (max(sizes) - sz) // 2), mk(sz))
                    x += sz + pad
        out = os.path.join(HERE, "preview", out_name)
        sheet.save(out)
        print("wrote", out, sheet.size)

main()
