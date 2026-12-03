#!/usr/bin/env python3
"""Flatten a Chromium screenshot into an opaque sRGB PNG (no alpha channel) and verify it.
usage: finalize.py <in.png> <out.png> [--size N]
"""
import sys, io
from PIL import Image, ImageCms

def main():
    args = sys.argv[1:]
    size = 1024
    if "--size" in args:
        i = args.index("--size"); size = int(args[i + 1]); del args[i:i + 2]
    src, dst = args
    im = Image.open(src)
    if im.mode in ("RGBA", "LA", "P"):
        im = im.convert("RGBA")
        bg = Image.new("RGB", im.size, (0, 0, 0))
        bg.paste(im, mask=im.split()[3])
        im = bg
    else:
        im = im.convert("RGB")
    assert im.size == (size, size), f"unexpected size {im.size}"
    prof = bytearray(ImageCms.ImageCmsProfile(ImageCms.createProfile("sRGB")).tobytes())
    # The ICC header (bytes 24..35) holds the creation date. Pin it so rebuilds are byte-identical.
    prof[24:36] = (2000).to_bytes(2, "big") + (1).to_bytes(2, "big") + (1).to_bytes(2, "big") + bytes(6)
    prof = bytes(prof)
    im.save(dst, "PNG", icc_profile=prof, optimize=True)
    chk = Image.open(dst)
    assert chk.mode == "RGB", f"mode {chk.mode} has alpha or is not RGB"
    assert chk.size == (size, size)
    print(f"ok {dst}: {chk.size[0]}x{chk.size[1]} mode={chk.mode} icc={'yes' if chk.info.get('icc_profile') else 'no'}")

main()
