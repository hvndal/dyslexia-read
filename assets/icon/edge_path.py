#!/usr/bin/env python3
"""Prints the SVG path `d` for the faint inner border ("edge") of the app icon.

usage: edge_path.py [inset] [corner_smoothing]      (defaults: 44 0.6)

The icon file is a full-bleed square and iOS applies its own corner mask, so the ring cannot sit on the
file edge (the mask would clip it at the corners). It is inset instead, and its corners follow Apple's
"continuous" (squircle) corner: a 0.2237 * 1024 = 229 px nominal radius with 60 % corner smoothing, built with
the same cubic / arc / cubic construction that Figma uses for its corner smoothing. The ring is that
shape shrunk by `inset` on every side with the radius reduced by `inset`, so the gap to the mask stays
nearly constant all the way round.

How good is the match? The exact iOS mask is not available here. Against three stand-in masks (a plain
r = 229 rounded rectangle, an n = 5 superellipse and the smoothed shape above) the gap of a 44 px ring varies by
about 4 px at 1024 (see README), which is under 1 px at 180 px, the real 3x home-screen size.

The output is pasted into icon.svg as the `edge` path (stroke only, round joins, no fill).
"""
import math
import sys

W = 1024.0
NOMINAL_RADIUS = 229.0  # 0.2237 * 1024, the usual iOS app icon corner radius


def squircle_path(inset: float, smooth: float = 0.6) -> str:
    size = W - 2 * inset
    r = NOMINAL_RADIUS - inset
    p = min((1 + smooth) * r, size / 2)
    arc_measure = 90 * (1 - smooth)
    arc_len = math.sin(math.radians(arc_measure / 2)) * r * math.sqrt(2)
    alpha = (90 - arc_measure) / 2
    p3p4 = r * math.tan(math.radians(alpha / 2))
    beta = 45 * smooth
    c = p3p4 * math.cos(math.radians(beta))
    d = c * math.tan(math.radians(beta))
    b = (p - arc_len - c - d) / 3
    a = 2 * b

    # Top-right corner in local coordinates (origin top-left of the inset square), clockwise.
    x0, y0 = size - p, 0.0
    c1 = [(x0 + a, y0), (x0 + a + b, y0), (x0 + a + b + c, y0 + d)]
    e1 = c1[-1]
    cx, cy = size - r, r  # arc centre
    ang = math.atan2(e1[1] - cy, e1[0] - cx) + math.radians(arc_measure)
    e2 = (cx + r * math.cos(ang), cy + r * math.sin(ang))
    c2 = [(e2[0] + d, e2[1] + c), (e2[0] + d, e2[1] + b + c), (e2[0] + d, e2[1] + a + b + c)]
    corner = {"start": (x0, y0), "c1": c1, "arc": e2, "c2": c2}

    def rot(pt, k):  # rotate k * 90 degrees clockwise about the centre of the inset square
        x, y = pt[0] - size / 2, pt[1] - size / 2
        for _ in range(k):
            x, y = -y, x
        return (x + size / 2 + inset, y + size / 2 + inset)

    def f(pt):
        return "%.2f %.2f" % pt

    out = []
    for k in range(4):
        s = rot(corner["start"], k)
        out.append(("M" if k == 0 else "L") + f(s))
        out.append("C" + " ".join(f(rot(q, k)) for q in corner["c1"]))
        out.append("A%.2f %.2f 0 0 1 %s" % (r, r, f(rot(corner["arc"], k))))
        out.append("C" + " ".join(f(rot(q, k)) for q in corner["c2"]))
    out.append("Z")
    return " ".join(out)


if __name__ == "__main__":
    inset = float(sys.argv[1]) if len(sys.argv) > 1 else 44.0
    smooth = float(sys.argv[2]) if len(sys.argv) > 2 else 0.6
    print(squircle_path(inset, smooth))
