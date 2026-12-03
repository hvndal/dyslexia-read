#!/usr/bin/env python3
"""Checks the shipped icon PNGs and builds small-size review sheets.
usage: assets/icon/verify.py            (run after render.sh; needs Pillow)
Writes preview/review-sheet.png (preview only, not shipped): each variant at 60 and 120 px,
masked with an approximation of the iOS corner shape, on white, mid-grey and dark wallpapers.
"""
import os, sys
from PIL import Image, ImageDraw, ImageChops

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
    lo = min(sum(c) / 3 for n, c in colours); hi = max(sum(c) / 3 for n, c in colours)
    print(f"ok {name}: RGB 1024x1024, ICC yes, ground #%02X%02X%02X, %d colours, mean-channel range %.0f..%.0f"
          % (*next(iter(corners)), len(colours), lo, hi))
    return next(iter(corners))

def hexof(rgb): return (rgb[0] << 16) | (rgb[1] << 8) | rgb[2]

def squircle_mask(s):
    big = 4 * s
    m = Image.new("L", (big, big), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, big - 1, big - 1], radius=int(0.2237 * big), fill=255)
    return m.resize((s, s), Image.LANCZOS)

def main():
    grounds = {}
    for k, f in FILES.items():
        grounds[k] = check_png(f, os.path.join(ICONSET, f))
    # contrast of the design's own colours, sampled from the light master
    light = Image.open(os.path.join(ICONSET, FILES["light"]))
    ground = hexof(light.getpixel((5, 5)))
    band = hexof(light.getpixel((260, 480)))      # inside the band, left of the ink line
    ink = hexof(light.getpixel((350, 512)))       # centre of the ink line
    print("light  ink on band %.1f:1, ink on ground %.1f:1, band on ground %.2f:1" % (ratio(ink, band), ratio(ink, ground), ratio(band, ground)))
    dark = Image.open(os.path.join(ICONSET, FILES["dark"]))
    dg = hexof(dark.getpixel((5, 5))); db = hexof(dark.getpixel((260, 480))); di = hexof(dark.getpixel((350, 512)))
    print("dark   ink on band %.1f:1, ink on ground %.1f:1, band on ground %.2f:1" % (ratio(di, db), ratio(di, dg), ratio(db, dg)))
    tint = Image.open(os.path.join(ICONSET, FILES["tinted"]))
    tg = hexof(tint.getpixel((5, 5))); tb = hexof(tint.getpixel((260, 480))); ti = hexof(tint.getpixel((350, 512)))
    print("tinted ink on band %.1f:1, ink on ground %.1f:1, band on ground %.2f:1; neutral grey: %s" % (
        ratio(ti, tb), ratio(ti, tg), ratio(tb, tg), all(tint.getpixel(p)[0] == tint.getpixel(p)[1] == tint.getpixel(p)[2] for p in ((5, 5), (260, 480), (350, 512)))))
    # review sheet
    walls = [(0xF2, 0xF2, 0xF2), (0x8E, 0x8E, 0x8E), (0x1C, 0x1C, 0x1E)]   # preview backdrops only
    sizes = [60, 120]
    pad = 24
    cellw = sum(sizes) + pad * 3
    sheet = Image.new("RGB", (cellw * 3, (max(sizes) + pad * 2) * len(walls)), (0xF2, 0xF2, 0xF2))
    d = ImageDraw.Draw(sheet)
    for r, w in enumerate(walls):
        y0 = r * (max(sizes) + pad * 2)
        d.rectangle([0, y0, sheet.width, y0 + max(sizes) + pad * 2], fill=w)
        for c, k in enumerate(FILES):
            src = Image.open(os.path.join(ICONSET, FILES[k])).convert("RGB")
            x = c * cellw + pad
            for s in sizes:
                ic = src.resize((s, s), Image.LANCZOS)
                sheet.paste(ic, (x, y0 + pad + (max(sizes) - s) // 2), squircle_mask(s))
                x += s + pad
    out = os.path.join(HERE, "preview", "review-sheet.png")
    sheet.save(out)
    print("wrote", out, sheet.size)

main()
