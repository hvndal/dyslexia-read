#!/usr/bin/env python3
"""Measures how evenly the inner border in icon.svg follows the iOS icon corner mask.
usage: assets/icon/edge_check.py            (needs numpy)

The real iOS mask is not available on this machine, so the border centre line is compared with three
stand-ins for it, all at 1024 px:
  circ229      a plain rounded rectangle, radius 0.2237 * 1024 = 229 px
  superell5    the superellipse |x|^5 + |y|^5 = 1, a common approximation of the iOS icon shape
  smoothed60   a 229 px corner with 60 % corner smoothing (cubic / arc / cubic, as Figma builds it)
For each, prints the smallest and largest distance from the border centre line to the mask outline. The
border is 10 px wide, so subtract 5 px for the gap between its outer edge and the mask. A narrow spread
means the border keeps an even gap whichever stand-in is closest to Apple's real curve.
"""
import math
import pathlib
import re

import numpy as np

W = 1024.0
HERE = pathlib.Path(__file__).resolve().parent


def densify(p, step=1.0):
    out = []
    for a, b in zip(p[:-1], p[1:]):
        k = max(1, int(np.hypot(*(b - a)) / step))
        out.extend(a + (b - a) * t for t in np.linspace(0, 1, k, endpoint=False))
    return np.array(out)


def circ229(r=229.0):
    pts = []
    for cx, cy, a0, a1 in ((W - r, r, -90, 0), (W - r, W - r, 0, 90), (r, W - r, 90, 180), (r, r, 180, 270)):
        pts += [(cx + r * math.cos(math.radians(a)), cy + r * math.sin(math.radians(a))) for a in np.linspace(a0, a1, 200)]
    return densify(np.array(pts + [pts[0]]))


def superell5(n=5.0, n_pts=4000):
    t = np.linspace(0, 2 * math.pi, n_pts, endpoint=False)
    c, s = np.cos(t), np.sin(t)
    pts = np.stack([512 + 512 * np.sign(c) * np.abs(c) ** (2 / n), 512 + 512 * np.sign(s) * np.abs(s) ** (2 / n)], 1)
    return densify(np.vstack([pts, pts[:1]]))


def bez(p0, p1, p2, p3, k=60):
    t = np.linspace(0, 1, k)[:, None]
    return (1 - t) ** 3 * p0 + 3 * (1 - t) ** 2 * t * p1 + 3 * (1 - t) * t ** 2 * p2 + t ** 3 * p3


def smoothed60(r=229.0, smooth=0.6):
    p = min((1 + smooth) * r, W / 2)
    arc_measure = 90 * (1 - smooth)
    arc_len = math.sin(math.radians(arc_measure / 2)) * r * math.sqrt(2)
    p3p4 = r * math.tan(math.radians((90 - arc_measure) / 4))
    beta = 45 * smooth
    c = p3p4 * math.cos(math.radians(beta))
    d = c * math.tan(math.radians(beta))
    b = (p - arc_len - c - d) / 3
    a = 2 * b
    P = np.array
    s0 = P([W - p, 0.0])
    e1 = s0 + P([a + b + c, d])
    ctr = P([W - r, r])
    ang0 = math.atan2(e1[1] - ctr[1], e1[0] - ctr[0])
    arc = np.array([ctr + r * P([math.cos(ang0 + q), math.sin(ang0 + q)]) for q in np.linspace(0, math.radians(arc_measure), 60)])
    e2 = arc[-1]
    corner = np.vstack([P([s0]), bez(s0, s0 + P([a, 0]), s0 + P([a + b, 0]), e1), arc,
                        bez(e2, e2 + P([d, c]), e2 + P([d, b + c]), e2 + P([d, a + b + c])), P([[W, p]])])
    quads = []
    for k in range(4):
        th = math.radians(90 * k)
        rot = np.array([[math.cos(th), -math.sin(th)], [math.sin(th), math.cos(th)]])
        quads.append((corner - 512) @ rot.T + 512)
    allp = np.vstack(quads)
    return densify(np.vstack([allp, allp[:1]]))


def sample_path(d):
    """Polyline of an SVG path made of M, L, C, A (small clockwise arcs) and Z, as edge_path.py writes it."""
    toks = re.findall(r"[MLCAZ]|-?\d+\.?\d*", d)
    i, cur, start, pts = 0, None, None, []

    def num():
        nonlocal i
        i += 1
        return float(toks[i - 1])

    while i < len(toks):
        t = toks[i]
        i += 1
        if t in "ML":
            cur = np.array([num(), num()])
            start = cur if t == "M" else start
            pts.append(cur)
        elif t == "C":
            p1, p2, p3 = (np.array([num(), num()]) for _ in range(3))
            pts += list(bez(cur, p1, p2, p3))
            cur = p3
        elif t == "A":
            r = num(); num(); num(); num(); num()
            end = np.array([num(), num()])
            mid, dv = (cur + end) / 2, end - cur
            half = np.hypot(*dv) / 2
            nrm = np.array([-dv[1], dv[0]]) / (2 * half)
            for sign in (1, -1):
                ctr = mid + sign * nrm * math.sqrt(max(r * r - half * half, 0))
                a0 = math.atan2(*(cur - ctr)[::-1])
                da = (math.atan2(*(end - ctr)[::-1]) - a0) % (2 * math.pi)
                if da < math.pi:
                    break
            pts += [ctr + r * np.array([math.cos(a0 + da * q), math.sin(a0 + da * q)]) for q in np.linspace(0, 1, 40)]
            cur = end
        elif t == "Z":
            pts.append(start)
    return densify(np.array(pts))


def min_dist(a, b):
    out = np.empty(len(a))
    for i in range(0, len(a), 500):
        out[i:i + 500] = np.sqrt(((a[i:i + 500, None, :] - b[None]) ** 2).sum(2)).min(1)
    return out


def main():
    svg = (HERE / "icon.svg").read_text()
    d = re.search(r'<path class="edge" d="([^"]+)"', svg).group(1)
    ring = sample_path(d)
    print("border centre line: bbox x %.1f..%.1f, y %.1f..%.1f" % (ring[:, 0].min(), ring[:, 0].max(), ring[:, 1].min(), ring[:, 1].max()))
    for name, mask in (("circ229", circ229()), ("superell5", superell5()), ("smoothed60", smoothed60())):
        dist = min_dist(ring[::4], mask)
        print("  vs %-10s centre line is %.1f .. %.1f px inside the mask outline" % (name, dist.min(), dist.max()))


main()
