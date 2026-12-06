#!/usr/bin/env python3
"""Pencil-on-paper icon concepts for Lagom, drawn procedurally (numpy + Pillow), so they are original and re-renderable.

    python3 pencil.py <out dir>          # all concepts
    python3 pencil.py --app-icon D       # install one concept as the app icon (light, dark, tinted)

Each concept is written as a 1024x1024 opaque PNG, plus sheet.png comparing them at large and home-screen sizes.
Design rules (dyslexia friendly): thick strokes, strong dark-on-cream contrast, shapes that cannot be mirrored into
another letter, nothing that depends on fine detail. Every concept carries the reading bar, the app's own feature.
"""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

N = 2048  # drawing size; output is half
CREAM = np.array([251, 248, 240], dtype=np.float32)
GRAPHITE = np.array([52, 38, 28], dtype=np.float32)
OCHRE = np.array([233, 205, 138], dtype=np.float32)
FONTS = Path(__file__).resolve().parents[3] / "DyslexiaRead" / "Resources" / "Fonts"


def noise(scale: int, rng) -> np.ndarray:
    """Smooth value noise in 0..1 with features about `scale` pixels wide."""
    small = rng.random((N // scale + 2, N // scale + 2)).astype(np.float32)
    img = Image.fromarray((small * 255).astype(np.uint8)).resize((N + 2 * scale, N + 2 * scale), Image.BICUBIC)
    return np.asarray(img, dtype=np.float32)[:N, :N] / 255.0


def paper(rng) -> np.ndarray:
    tone = (noise(3, rng) - 0.5) * 9 + (noise(140, rng) - 0.5) * 7
    return np.clip(CREAM[None, None, :] + tone[:, :, None], 0, 255)


def bezier(p0, p1, p2, p3, n=240):
    t = np.linspace(0, 1, n)[:, None]
    p0, p1, p2, p3 = map(np.array, (p0, p1, p2, p3))
    return ((1 - t) ** 3) * p0 + 3 * ((1 - t) ** 2) * t * p1 + 3 * (1 - t) * t * t * p2 + t ** 3 * p3


def path(*segments):
    """Segments are 2 points (straight) or 4 points (cubic), in 0..1000 icon units."""
    out = []
    for s in segments:
        if len(s) == 2:
            a, b = np.array(s[0], float), np.array(s[1], float)
            out.append(a + (b - a) * np.linspace(0, 1, 160)[:, None])
        else:
            out.append(bezier(*s))
    return np.concatenate(out) * (N / 1000.0)


def resample(points, step=2.0):
    seg = np.linalg.norm(np.diff(points, axis=0), axis=1)
    length = np.concatenate([[0], np.cumsum(seg)])
    if length[-1] == 0:
        return points
    at = np.arange(0, length[-1], step)
    return np.stack([np.interp(at, length, points[:, 0]), np.interp(at, length, points[:, 1])], axis=1)


class Pencil:
    """Graphite built up from many thin, light passes: darker where they cross, grainy where the paper shows."""

    def __init__(self, seed):
        self.rng = np.random.default_rng(seed)
        self.alpha = np.zeros((N, N), dtype=np.float32)

    def _lay(self, layer: Image.Image, strength: float):
        a = np.asarray(layer, dtype=np.float32) / 255.0 * strength
        self.alpha = 1 - (1 - self.alpha) * (1 - a)

    def stroke(self, points, width, passes=13, wobble=4.0, strength=0.46):
        pts = resample(points)
        n = len(pts)
        if n < 2:
            return
        w = width * N / 1000.0
        s = np.linspace(0, 1, n)
        tangent = np.gradient(pts, axis=0)
        tangent /= np.maximum(np.linalg.norm(tangent, axis=1)[:, None], 1e-6)
        normal = np.stack([-tangent[:, 1], tangent[:, 0]], axis=1)
        for k in range(passes):
            phase = self.rng.random(2) * math.tau
            drift = (np.sin(s * math.tau * 0.9 + phase[0]) * wobble
                     + np.sin(s * math.tau * 3.3 + phase[1]) * wobble * 0.4
                     + self.rng.normal(0, 0.5, n))
            offset = ((k + self.rng.random()) / passes - 0.5) * w * 0.9
            line = pts + normal * (drift + offset)[:, None]
            # Each pass starts and stops in a slightly different place, and some overshoot, like a sketch.
            over = tangent[0] * -self.rng.uniform(-6, 14), tangent[-1] * self.rng.uniform(-6, 14)
            line = np.concatenate([[line[0] + over[0]], line, [line[-1] + over[1]]])
            layer = Image.new("L", (N, N), 0)
            ImageDraw.Draw(layer).line([tuple(p) for p in line], fill=255,
                                       width=max(2, int(w * self.rng.uniform(0.10, 0.19))), joint="curve")
            self._lay(layer, strength * self.rng.uniform(0.75, 1.15))

    def hatch(self, area: Image.Image, angle=-38, gap=13, strength=0.62, body=0.30):
        """Fill a shape with diagonal pencil hatching."""
        inside = np.asarray(area, dtype=np.float32) / 255.0
        for pass_no, (turn, g, st) in enumerate(((0, gap, strength), (11, gap * 2.1, strength * 0.7))):
            layer = Image.new("L", (N, N), 0)
            d = ImageDraw.Draw(layer)
            a = math.radians(angle + turn)
            u = np.array([math.cos(a), math.sin(a)])
            v = np.array([-u[1], u[0]])
            centre = np.array([N / 2, N / 2])
            for off in np.arange(-N * 0.75, N * 0.75, g):
                o = off + self.rng.normal(0, g * 0.18)
                t = np.linspace(-N * 0.75, N * 0.75, 60)
                pts = centre + u * t[:, None] + v * (o + self.rng.normal(0, 1.6, len(t)))[:, None]
                d.line([tuple(p) for p in pts], fill=int(self.rng.uniform(170, 255)),
                       width=int(self.rng.uniform(4, 8)), joint="curve")
            a_map = np.asarray(layer, dtype=np.float32) / 255.0 * inside * st
            self.alpha = 1 - (1 - self.alpha) * (1 - a_map)
        self.alpha = 1 - (1 - self.alpha) * (1 - inside * body)

    def composite(self, base) -> np.ndarray:
        tooth = noise(3, self.rng) * 0.6 + noise(8, self.rng) * 0.4  # paper grain showing through graphite
        grain = np.clip((tooth - 0.22) * 2.6, 0.0, 1.0)
        alpha = np.clip(self.alpha * (0.62 + 0.55 * grain), 0, 0.97)[:, :, None]
        return base * (1 - alpha) + GRAPHITE[None, None, :] * alpha


def glyph(text, font_file, size, centre):
    """Mask of a word set in a bundled font, with a slightly unsteady edge, and its outlines."""
    font = ImageFont.truetype(str(FONTS / font_file), int(size * N / 1000))
    mask = Image.new("L", (N, N), 0)
    d = ImageDraw.Draw(mask)
    box = d.textbbox((0, 0), text, font=font)
    x = centre[0] * N / 1000 - (box[0] + box[2]) / 2
    y = centre[1] * N / 1000 - (box[1] + box[3]) / 2
    d.text((x, y), text, font=font, fill=255)
    a = np.asarray(mask)
    rng = np.random.default_rng(99)
    yy, xx = np.mgrid[0:N, 0:N]
    dx = ((noise(70, rng) - 0.5) * 12).astype(np.int32)
    dy = ((noise(70, rng) - 0.5) * 12).astype(np.int32)
    wobbled = a[np.clip(yy + dy, 0, N - 1), np.clip(xx + dx, 0, N - 1)]
    return Image.fromarray(wobbled)


def letters(text, font_file, size, cx, baseline):
    """Like glyph(), but placed by baseline so separate letters line up."""
    font = ImageFont.truetype(str(FONTS / font_file), int(size * N / 1000))
    mask = Image.new("L", (N, N), 0)
    d = ImageDraw.Draw(mask)
    box = d.textbbox((0, 0), text, font=font, anchor="ls")
    d.text((cx * N / 1000 - (box[0] + box[2]) / 2, baseline * N / 1000), text, font=font, fill=255, anchor="ls")
    rng = np.random.default_rng(99)
    yy, xx = np.mgrid[0:N, 0:N]
    dx = ((noise(70, rng) - 0.5) * 12).astype(np.int32)
    dy = ((noise(70, rng) - 0.5) * 12).astype(np.int32)
    return Image.fromarray(np.asarray(mask)[np.clip(yy + dy, 0, N - 1), np.clip(xx + dx, 0, N - 1)])


def ink(p: "Pencil", mask: Image.Image, width=13):
    p.hatch(mask, gap=11, strength=0.85, body=0.55)
    outline(p, mask, width=width)


def open_book(p: "Pencil", left=86, right=914, top=262, bottom=778, mid=500, width=34, spine=True):
    sag = 66
    for edge, other in ((left, 1), (right, -1)):
        p.stroke(path([(mid, top + 40), (mid - other * 90, top - 30), (edge + other * 190, top - 34), (edge, top + 6)]), width, strength=0.6)
        p.stroke(path([(edge, bottom - 34), (edge + other * 190, bottom - sag - 14), (mid - other * 90, bottom - 52), (mid, bottom + 14)]), width, strength=0.6)
        p.stroke(path([(edge, top + 6), (edge, bottom - 34)]), width, strength=0.6)
    if spine:
        p.stroke(path([(mid, top + 40), (mid, bottom + 14)]), width * 0.75, passes=8, strength=0.55)


def outline(p: "Pencil", mask: Image.Image, width=9):
    """Two loose passes round the edge of a shape."""
    edge = np.asarray(mask.filter(ImageFilter.MaxFilter(width)), np.int16) - np.asarray(
        mask.filter(ImageFilter.MinFilter(3)), np.int16)
    edge = Image.fromarray(np.clip(edge, 0, 255).astype(np.uint8))
    p._lay(edge, 0.85)
    p._lay(edge.rotate(0.35, resample=Image.BILINEAR, center=(N / 2, N / 2)), 0.45)


def marker(base, x0, y0, x1, y1, seed) -> np.ndarray:
    """A flat highlighter swipe: slightly uneven edges and streaks, multiplied into the paper."""
    rng = np.random.default_rng(seed)
    k = N / 1000.0
    xs = np.linspace(x0, x1, 40)
    top = [(x * k, (y0 + rng.normal(0, 3.0) + 6 * math.sin(i / 9)) * k) for i, x in enumerate(xs)]
    bottom = [(x * k, (y1 + rng.normal(0, 3.0) + 6 * math.sin(i / 9)) * k) for i, x in enumerate(xs)]
    layer = Image.new("L", (N, N), 0)
    ImageDraw.Draw(layer).polygon(top + bottom[::-1], fill=255)
    m = np.asarray(layer.filter(ImageFilter.GaussianBlur(2.5)), dtype=np.float32) / 255.0
    streak = Image.fromarray((rng.random((90, 1)) * 255).astype(np.uint8)).resize((N, N), Image.BICUBIC)
    density = 0.86 + 0.14 * np.asarray(streak, dtype=np.float32) / 255.0
    alpha = np.clip(m * density, 0, 1)[:, :, None]
    if CREAM.mean() < 128:  # dark paper: lay the colour on top, multiplying would turn it black
        return base * (1 - alpha) + OCHRE[None, None, :] * alpha
    return base * (1 - alpha) + (base * (OCHRE[None, None, :] / CREAM[None, None, :])) * alpha


# ---- concepts -------------------------------------------------------------------------------------------------------

def concept_letter():
    """A lowercase l in Atkinson Hyperlegible (its tail keeps it from being read as I or 1), on the reading bar."""
    rng = np.random.default_rng(1)
    img = marker(paper(rng), 150, 615, 860, 760, 11)
    p = Pencil(2)
    mask = glyph("l", "AtkinsonHyperlegible-Bold.ttf", 880, (522, 495))
    p.hatch(mask, gap=11, strength=0.85, body=0.55)
    outline(p, mask, width=15)
    p.stroke(path([(150, 806), (860, 794)]), 12, passes=3, wobble=2.0, strength=0.3)  # a faint construction line
    return p.composite(img)


def concept_book():
    """An open book with the reading bar across both pages."""
    rng = np.random.default_rng(3)
    img = marker(paper(rng), 190, 462, 815, 566, 13)
    p = Pencil(4)
    left_top = path([(502, 322), (420, 250), (270, 248), (146, 292)])
    right_top = path([(502, 322), (590, 250), (735, 248), (856, 292)])
    left_bottom = path([(146, 722), (270, 678), (420, 688), (502, 756)])
    right_bottom = path([(502, 756), (590, 688), (735, 678), (856, 722)])
    for stroke in (left_top, right_top, left_bottom, right_bottom):
        p.stroke(stroke, 40)
    p.stroke(path([(146, 292), (142, 722)]), 40)
    p.stroke(path([(856, 292), (860, 722)]), 40)
    p.stroke(path([(502, 322), (500, 500), (503, 630), (502, 756)]), 34)
    p.stroke(path([(240, 514), (420, 512)]), 38, wobble=2.0)
    p.stroke(path([(584, 514), (718, 512)]), 38, wobble=2.0)
    return p.composite(img)


def concept_page():
    """One page, three roomy lines, the middle one marked."""
    rng = np.random.default_rng(5)
    img = marker(paper(rng), 292, 478, 712, 590, 15)
    p = Pencil(6)
    p.stroke(path([(244, 156), (622, 154)]), 38)
    p.stroke(path([(622, 154), (764, 296)]), 38)
    p.stroke(path([(764, 296), (760, 846)]), 38)
    p.stroke(path([(760, 846), (240, 850)]), 38)
    p.stroke(path([(240, 850), (244, 156)]), 38)
    p.stroke(path([(622, 154), (616, 250), (620, 292), (764, 296)]), 30, wobble=2.0)
    p.stroke(path([(334, 400), (560, 397)]), 46, wobble=2.0)
    p.stroke(path([(334, 534), (668, 532)]), 46, wobble=2.0)
    p.stroke(path([(334, 668), (606, 666)]), 46, wobble=2.0)
    return p.composite(img)


def concept_la():
    """The first two letters of the name in the wordmark's serif: editorial, and never read as a number."""
    rng = np.random.default_rng(9)
    img = marker(paper(rng), 120, 575, 885, 720, 19)
    p = Pencil(10)
    mask = glyph("la", "Literata-Bold.ttf", 640, (505, 490))
    p.hatch(mask, gap=11, strength=0.85, body=0.55)
    outline(p, mask, width=13)
    return p.composite(img)


CONCEPTS = [("A", "letter", concept_letter), ("B", "book", concept_book), ("C", "page", concept_page),
            ("D", "la", concept_la)]


def combo_spread():
    """One letter on each page of the open book, with the reading bar across both."""
    rng = np.random.default_rng(41)
    img = marker(paper(rng), 140, 556, 862, 668, 43)
    p = Pencil(42)
    open_book(p)
    ink(p, letters("l", "Literata-Bold.ttf", 430, 298, 652))
    ink(p, letters("a", "Literata-Bold.ttf", 430, 704, 652))
    return p.composite(img)


def combo_rise():
    """"la" rising out of an open book."""
    rng = np.random.default_rng(51)
    img = marker(paper(rng), 150, 486, 856, 612, 53)
    p = Pencil(52)
    ink(p, letters("la", "Literata-Bold.ttf", 540, 504, 626), width=13)
    for edge, other in ((96, 1), (904, -1)):
        p.stroke(path([(500, 760), (500 - other * 80, 690), (edge + other * 180, 668), (edge, 700)]), 42, strength=0.62)
        p.stroke(path([(500, 852), (500 - other * 80, 788), (edge + other * 180, 766), (edge, 800)]), 42, strength=0.62)
        p.stroke(path([(edge, 700), (edge, 800)]), 36, strength=0.6)
    p.stroke(path([(500, 760), (500, 852)]), 30, passes=8, strength=0.55)
    return p.composite(img)


def combo_page():
    """The name on the left page, two quiet lines on the right."""
    rng = np.random.default_rng(61)
    img = marker(paper(rng), 140, 520, 862, 640, 63)
    p = Pencil(62)
    open_book(p)
    ink(p, letters("la", "Literata-Bold.ttf", 300, 293, 622), width=11)
    p.stroke(path([(584, 440), (790, 438)]), 38, strength=0.6)
    p.stroke(path([(584, 582), (812, 580)]), 38, strength=0.6)
    return p.composite(img)


COMBOS = [("E", "spread", combo_spread), ("F", "rising", combo_rise), ("G", "page", combo_page)]


def lockup(mark: Image.Image, out: Path):
    """The mark beside the word, for the website and store art."""
    global N
    rng = np.random.default_rng(21)
    base = paper(rng)
    base = marker(base, 130, 590, 870, 660, 31)
    p = Pencil(22)
    mask = glyph("lagom", "Literata-Bold.ttf", 270, (500, 520))
    p.hatch(mask, gap=10)
    outline(p, mask, width=7)
    arr = np.clip(p.composite(base), 0, 255).astype(np.uint8)
    word = Image.fromarray(arr, "RGB").crop((0, int(N * 0.30), N, int(N * 0.74)))
    board = Image.new("RGB", (N, word.height), tuple(int(c) for c in CREAM))
    board.paste(word, (0, 0))
    board.resize((1600, int(1600 * word.height / N)), Image.LANCZOS).save(out)


def rounded(icon: Image.Image, size: int) -> Image.Image:
    im = icon.resize((size, size), Image.LANCZOS).convert("RGBA")
    mask = Image.new("L", (size * 4, size * 4), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, size * 4 - 1, size * 4 - 1), radius=int(size * 4 * 0.2237), fill=255)
    im.putalpha(mask.resize((size, size), Image.LANCZOS))
    return im


def sheet(icons, out: Path):
    W, H = 1600, 2000
    board = Image.new("RGB", (W, H), (228, 222, 210))
    d = ImageDraw.Draw(board)
    label = ImageFont.truetype(str(FONTS / "Literata-Bold.ttf"), 54)
    small = ImageFont.truetype(str(FONTS / "AtkinsonHyperlegible-Regular.ttf"), 30)
    for i, (letter, name, icon) in enumerate(icons):
        x, y = 80 + (i % 2) * 760, 70 + (i // 2) * 960
        big = rounded(icon, 680)
        board.paste(big, (x, y), big)
        d.text((x, y + 700), f"{letter}  {name}", font=label, fill=(40, 30, 22))
        for j, size in enumerate((120, 80, 58)):  # home screen, search, settings
            mini = rounded(icon, size)
            board.paste(mini, (x + 330 + j * 140 - (size - 80) // 2, y + 760 + (120 - size) // 2), mini)
        d.text((x, y + 790), "at phone sizes", font=small, fill=(90, 78, 64))
    board.save(out)


def export_app_icon(letter: str, dest: Path):
    """Write the chosen concept as the app's three icons: light, dark and tinted (grey on dark, iOS adds the tint)."""
    global CREAM, GRAPHITE, OCHRE
    make = {c[0]: c[2] for c in CONCEPTS + COMBOS}[letter]
    saved = CREAM, GRAPHITE, OCHRE
    palettes = {
        "AppIcon": saved,
        "AppIcon-Dark": ((42, 38, 34), (240, 232, 215), (122, 96, 46)),
        "AppIcon-Tinted": ((39, 39, 39), (244, 244, 244), (104, 104, 104)),
    }
    for name, colours in palettes.items():
        CREAM, GRAPHITE, OCHRE = (np.array(c, dtype=np.float32) for c in colours)
        icon = Image.fromarray(np.clip(make(), 0, 255).astype(np.uint8), "RGB").resize((1024, 1024), Image.LANCZOS)
        if name == "AppIcon-Tinted":
            icon = icon.convert("L").convert("RGB")
        icon.save(dest / f"{name}.png")
        print("wrote", dest / f"{name}.png")
    CREAM, GRAPHITE, OCHRE = saved


def main():
    if len(sys.argv) > 2 and sys.argv[1] == "--app-icon":
        root = Path(__file__).resolve().parents[3]
        export_app_icon(sys.argv[2], root / "DyslexiaRead" / "Resources" / "Assets.xcassets" / "AppIcon.appiconset")
        return
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "out")
    out.mkdir(parents=True, exist_ok=True)
    icons = []
    for letter, name, make in CONCEPTS:
        arr = np.clip(make(), 0, 255).astype(np.uint8)
        icon = Image.fromarray(arr, "RGB").resize((1024, 1024), Image.LANCZOS)
        icon.save(out / f"{letter}-{name}.png")
        icons.append((letter, name, icon))
        print("drew", letter, name)
    sheet(icons, out / "sheet.png")
    lockup(icons[0][2], out / "wordmark.png")
    combos = []
    for letter, name, make in COMBOS:
        icon = Image.fromarray(np.clip(make(), 0, 255).astype(np.uint8), "RGB").resize((1024, 1024), Image.LANCZOS)
        icon.save(out / f"{letter}-{name}.png")
        combos.append((letter, name, icon))
        print("drew", letter, name)
    combos.append(("D", "la (before)", icons[3][2]))
    sheet(combos, out / "combo-sheet.png")


if __name__ == "__main__":
    main()
