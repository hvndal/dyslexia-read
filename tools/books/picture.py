#!/usr/bin/env python3
"""Makes one picture ready for a book: cut, make smaller, save as WebP. Needs Pillow.

    picture.py IN OUT.webp [--long 1400] [--crop x,y,w,h] [--cover] [--focus 0.5,0.5] [--quality 80]

--crop is in pixels of the original. --cover cuts to 600 x 790 around --focus (0,0 is top left)."""
import argparse
from PIL import Image, ImageOps

a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
a.add_argument("source"); a.add_argument("target")
a.add_argument("--long", type=int, default=1400); a.add_argument("--crop"); a.add_argument("--cover", action="store_true")
a.add_argument("--focus", default="0.5,0.5"); a.add_argument("--quality", type=int, default=80)
o = a.parse_args()
Image.MAX_IMAGE_PIXELS = 400_000_000
im = ImageOps.exif_transpose(Image.open(o.source)).convert("RGB")
if o.crop:
    x, y, w, h = (int(v) for v in o.crop.split(","))
    im = im.crop((x, y, x + w, y + h))
if o.cover:
    fx, fy = (float(v) for v in o.focus.split(","))
    im = ImageOps.fit(im, (600, 790), Image.LANCZOS, centering=(fx, fy))
elif max(im.size) > o.long:
    im.thumbnail((o.long, o.long), Image.LANCZOS)
im.save(o.target, "WEBP", quality=o.quality, method=6)
print(f"{o.target} {im.size[0]}x{im.size[1]}")
