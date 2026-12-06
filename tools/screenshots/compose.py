#!/usr/bin/env python3
"""Compose App Store screenshots from native CI simulator captures.

Reads raw simulator screenshots from <shots>/<locale>/{iphone,ipad}/*.png,
localized captions from appstore/final/<locale>/screenshot_captions.txt
and DyslexiaRead/Resources/Localizable.xcstrings, and renders opaque RGB PNGs
matching the Figma Store art layout (1320x2868 iPhone 6.9", 2064x2752 iPad 13")
into assets/store/<locale>/{iphone,ipad}/.

Usage:
  python3 tools/screenshots/compose.py --shots /path/to/shots
  python3 tools/screenshots/compose.py --shots /path/to/shots --store-url apps.apple.com/app/id123456
"""
import sys

sys.dont_write_bytecode = True

import argparse
import json
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
FINAL_DIR = ROOT / "appstore" / "final"
XCSTRINGS = ROOT / "DyslexiaRead" / "Resources" / "Localizable.xcstrings"
LITERATA = ROOT / "DyslexiaRead" / "Resources" / "Fonts" / "Literata-Regular.ttf"
ATKINSON = ROOT / "DyslexiaRead" / "Resources" / "Fonts" / "AtkinsonHyperlegible-Regular.ttf"
OUT_DEFAULT = ROOT / "assets" / "store"

BG_COLOR = (251, 248, 240)
BORDER_COLOR = (124, 110, 94)
CAPTION_COLOR = (31, 31, 31)
BRAND_COLOR = (104, 100, 91)
URL_COLOR = (174, 172, 167)

STORE_LOCALES = (
    "en es fr fr-CA de it pt-BR pt-PT nl sv da nb fi pl cs sk hu ro hr ca tr id ms vi"
).split()

# Ordered store scenes: (output_filename, raw_scene_filename, caption_source)
# caption_source is an integer line index (0-based) into screenshot_captions.txt,
# or a string key into Localizable.xcstrings.
SCENES = [
    ("01-reading-page.png", "01-reading.png", 0),
    ("02-comfort-filter.png", "02-comfort.png", 2),
    ("03-listening.png", "03-listening.png", 3),
    ("04-hear-a-word.png", "04-word.png", "Press and hold a word to hear it"),
    ("05-soft-dark.png", "05-dark.png", 1),
    ("06-share-import.png", "06-library.png", 4),
]

DEVICE_SPECS = {
    "iphone": {
        "canvas": (1320, 2868),
        "frame": (154, 450, 1012, 2199),
        "radius": 110,
        "border_px": 2,
        "caption_x": 154,
        "caption_max_w": 1012,
        "caption_top": 140,
        "caption_bottom": 415,
        "caption_size": 98,
        "brand_y": 2742,
        "brand_size": 44,
        "url_size": 32,
    },
    "ipad": {
        "canvas": (2064, 2752),
        "frame": (310, 560, 1444, 1926),
        "radius": 45,
        "border_px": 2,
        "caption_x": 310,
        "caption_max_w": 1444,
        "caption_top": 155,
        "caption_bottom": 500,
        "caption_size": 104,
        "brand_y": 2604,
        "brand_size": 44,
        "url_size": 32,
    },
}


def load_xcstrings() -> dict:
    return json.loads(XCSTRINGS.read_text(encoding="utf-8"))["strings"]


def localized_string(xc: dict, key: str, locale: str) -> str:
    if locale == "en":
        return key
    entry = xc.get(key, {}).get("localizations", {}).get(locale, {})
    return entry.get("stringUnit", {}).get("value", key)


def load_captions(locale: str, xc: dict) -> dict[int | str, str]:
    cap_file = FINAL_DIR / locale / "screenshot_captions.txt"
    lines = cap_file.read_text(encoding="utf-8").splitlines()
    result: dict[int | str, str] = {i: line for i, line in enumerate(lines)}
    result["Press and hold a word to hear it"] = localized_string(
        xc, "Press and hold a word to hear it", locale
    )
    return result


def wrap_lines(draw: ImageDraw.ImageDraw, text: str, font: ImageFont.FreeTypeFont, max_w: int) -> list[str]:
    words = text.split()
    if not words:
        return [""]
    lines: list[str] = []
    cur = words[0]
    for w in words[1:]:
        candidate = f"{cur} {w}"
        if draw.textlength(candidate, font=font) <= max_w:
            cur = candidate
        else:
            lines.append(cur)
            cur = w
    lines.append(cur)
    return lines


def fit_caption(
    draw: ImageDraw.ImageDraw,
    text: str,
    font_path: Path,
    start_size: int,
    max_w: int,
    max_h: int,
    max_lines: int = 2,
) -> tuple[ImageFont.FreeTypeFont, list[str], int]:
    for size in range(start_size, 52, -2):
        font = ImageFont.truetype(str(font_path), size=size)
        lines = wrap_lines(draw, text, font, max_w)
        if len(lines) > max_lines:
            continue
        line_h = int(size * 1.18)
        total_h = line_h * len(lines)
        if total_h <= max_h and all(draw.textlength(ln, font=font) <= max_w for ln in lines):
            return font, lines, line_h
    font = ImageFont.truetype(str(font_path), size=52)
    lines = wrap_lines(draw, text, font, max_w)
    return font, lines[:max_lines], int(52 * 1.18)


def compose_one(
    raw_path: Path,
    out_path: Path,
    caption: str,
    brand: str,
    store_url: str,
    spec: dict,
) -> None:
    cw, ch = spec["canvas"]
    fx, fy, fw, fh = spec["frame"]
    radius = spec["radius"]
    border_px = spec["border_px"]

    canvas = Image.new("RGB", (cw, ch), BG_COLOR)
    draw = ImageDraw.Draw(canvas)

    # Caption
    font_cap, lines, line_h = fit_caption(
        draw,
        caption,
        LITERATA,
        spec["caption_size"],
        spec["caption_max_w"],
        spec["caption_bottom"] - spec["caption_top"],
    )
    total_cap_h = line_h * len(lines)
    # Vertically center 1-line captions nicely; keep 2-line captions anchored with balanced breathing room
    cap_y = spec["caption_top"] + max(0, (spec["caption_bottom"] - spec["caption_top"] - total_cap_h) // 2)
    for idx, line in enumerate(lines):
        draw.text((spec["caption_x"], cap_y + idx * line_h), line, font=font_cap, fill=CAPTION_COLOR)

    # Framed real screenshot (2x supersampled rounded mask + crisp 1x/2x border)
    ss = 2
    shot = Image.open(raw_path).convert("RGB").resize((fw, fh), Image.Resampling.LANCZOS)
    mask_hi = Image.new("L", (fw * ss, fh * ss), 0)
    ImageDraw.Draw(mask_hi).rounded_rectangle(
        (0, 0, fw * ss - 1, fh * ss - 1), radius=radius * ss, fill=255
    )
    mask = mask_hi.resize((fw, fh), Image.Resampling.LANCZOS)
    canvas.paste(shot, (fx, fy), mask)

    # Anti-aliased hairline border drawn via 2x RGBA overlay
    border_hi = Image.new("RGBA", ((fw + 8) * ss, (fh + 8) * ss), (0, 0, 0, 0))
    ImageDraw.Draw(border_hi).rounded_rectangle(
        (4 * ss, 4 * ss, (fw + 4) * ss - 1, (fh + 4) * ss - 1),
        radius=radius * ss,
        outline=BORDER_COLOR + (255,),
        width=border_px * ss,
    )
    border_img = border_hi.resize((fw + 8, fh + 8), Image.Resampling.LANCZOS)
    canvas.paste(border_img, (fx - 4, fy - 4), border_img)

    # Bottom wordmark (left) and store URL placeholder (right)
    brand_font = ImageFont.truetype(str(LITERATA), size=spec["brand_size"])
    url_font = ImageFont.truetype(str(ATKINSON), size=spec["url_size"])
    draw.text((fx, spec["brand_y"]), brand, font=brand_font, fill=BRAND_COLOR)
    url_w = draw.textlength(store_url, font=url_font)
    # Align baseline visually with the wordmark
    draw.text((fx + fw - url_w, spec["brand_y"] + 8), store_url, font=url_font, fill=URL_COLOR)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    # 256-color opaque palette keeps crisp Literata/Atkinson typography while cutting repo weight by ~50%
    pal = canvas.quantize(colors=256, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    pal.save(out_path, format="PNG", optimize=True)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--shots", required=True, help="Directory with raw <locale>/{iphone,ipad}/*.png")
    ap.add_argument("--out", default=str(OUT_DEFAULT), help="Output directory (default assets/store)")
    ap.add_argument("--brand", default="Lagom", help="Brand wordmark (default Lagom)")
    ap.add_argument("--store-url", default="{{STORE_URL}}", help="Store URL text (default {{STORE_URL}})")
    ap.add_argument("--locale", default="", help="Comma-separated locales (default all 24 store locales)")
    a = ap.parse_args()

    shots_dir = Path(a.shots)
    out_dir = Path(a.out)
    xc = load_xcstrings()
    locales = [x.strip() for x in a.locale.split(",") if x.strip()] or STORE_LOCALES

    total = 0
    missing: list[str] = []
    for loc in locales:
        caps = load_captions(loc, xc)
        for device, spec in DEVICE_SPECS.items():
            for out_name, raw_name, cap_key in SCENES:
                raw_path = shots_dir / loc / device / raw_name
                if not raw_path.is_file():
                    missing.append(str(raw_path))
                    continue
                out_path = out_dir / loc / device / out_name
                compose_one(raw_path, out_path, caps[cap_key], a.brand, a.store_url, spec)
                total += 1
    print(f"Composed {total} screenshot(s) into {out_dir}")
    if missing:
        print(f"Missing {len(missing)} raw screenshot(s), first few: {missing[:5]}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
