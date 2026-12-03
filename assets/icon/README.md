# App icon and launch assets

Everything here is the source for `DyslexiaRead/Resources/Assets.xcassets`.
Direction: `docs/CONTRACT-R2.md` section 7 ("Nordic reader": creamy ground, ink-brown line art, lots of air).

## What ships

| File (in `Assets.xcassets`) | What it is |
|---|---|
| `AppIcon.appiconset/AppIcon.png` | 1024x1024, opaque sRGB, no alpha, square (iOS applies the mask). Default "any" appearance: cream `#F8F4EA` ground. |
| `AppIcon.appiconset/AppIcon-Dark.png` | Same geometry, espresso `#2A2622` ground, cream lines. For the iOS 18+ Dark appearance. |
| `AppIcon.appiconset/AppIcon-Tinted.png` | Same geometry in neutral greys (the Dark look converted to luma). For the iOS 18+ Tinted appearance. |
| `AppIcon.appiconset/Contents.json` | Xcode 16 format: one `universal` / `platform: ios` / `1024x1024` entry per appearance (`luminosity` = `dark`, `tinted`). Unchanged this run. |
| `LaunchBackground.colorset` | Light `0xF8F4EA` (= `Theme.cream` bg), dark `0x222222`. Used by `UILaunchScreen.UIColorName`. |
| `AccentColor.colorset` | Light `0x6B4423` (oak, = `Theme.cream` accent), dark `0xD9C7A0` (sand). Used by `ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME`. |

All three icon PNGs are fully opaque: the App Store rejects an alpha channel on the 1024 icon. The
dark and tinted variants are opaque by choice too; Apple's guidance leans towards a transparent
background for the Dark slot, so revisit if the system background looks wrong next to the artwork.
The three `Illustration*.imageset` folders in the same catalog belong to the figma2 agent, not this one.

## The design

An open book drawn as two ink-brown (`#3A2A1A`) line pages on a soft cream ground. One quiet band
(`#DACDAE`, the reading-ruler idea) runs across the spread behind a single short ink line (the line
being read). No text bars, no letters, no fills on the pages, no gradients, no shadows, no pure white
or black. Everything inked is one 20 px stroke with round caps and joins, so it reads as one pen.
The art spans about 76% of the width (x 124..900), well inside the iOS corner mask.

Palette (light): ground `#F8F4EA`, ink `#3A2A1A`, band `#DACDAE`.
Palette (dark): ground `#2A2622`, ink `#EDE5D3`, band `#47403A`.
Palette (tinted): the dark palette in Rec. 709 luma greys (ground `#272727`, ink `#E5E5E5`, band `#414141`).

Two choices that go beyond the contract text, both made after looking at 60 px renders:

- **Band is `#DACDAE`, not `#E6DCC2`.** CONTRACT-R2 gives both tones. `#E6DCC2` (the cream theme's bar)
  is only 1.24:1 against the ground and almost disappears at 60 px (see `alt/B-lighter-band.png`).
  `#DACDAE` (the oat theme's bar) is 1.43:1 and still reads as a quiet band. The ink carries the icon.
- **Tinted is derived from the Dark palette, not the Light one.** iOS tints by luminance (lighter =
  more tint). Greys of a cream ground would be a near-white slab; a dark-grey ground with light lines
  tints the way Apple's templates do. This is reasoning about the documented behaviour, not something
  seen on a device.

Measured contrast (WCAG 2.x, `verify.py`): light ink on ground 12.5:1, ink on band 8.7:1, band on
ground 1.43:1 (deliberately soft). Dark ink on ground 12.0:1, band on ground 1.47:1. Tinted ink on
ground 11.9:1, band on ground 1.46:1. The darkest light-icon colour is the ink `#3A2A1A` and the lightest is the
ground `#F8F4EA`. No pixel is `0x000000` or `0xFFFFFF` in any variant (checked).

## Critique (looked at the 1024 files and 60 / 120 px renders, `preview/review-sheet.png`)

- **Reads at 60 px:** yes as "an open book". The two page outlines and the gutter survive; the band
  is a faint pale bar and the single ink line shrinks to a short dash. It is calm and nothing is
  speckled, which suits a visual-snow audience.
- **Is it too empty?** Somewhat. It is a clean but fairly generic open-book glyph; the band and
  line are what make it "a reader with a ruler", and at 60 px those are the weakest part. The lower
  half of the pages is pure air by design. If it feels anonymous in review, the fix is a stronger
  band, not more lines: `alt/A-fuller-page.png` (eight faint lines) turns busy and striped at 60 px,
  which is the high-frequency texture this app avoids elsewhere, so it is not shipped.
- **Weak spot, cream on a light wallpaper:** the light icon's ground (`#F8F4EA`) is close to a
  white or very light grey wallpaper (`review-sheet.png`, top row), so the tile has almost no edge
  there. It looks right on mid-grey and dark wallpapers. This follows from the "creamy ground" brief;
  iOS may add its own edge treatment on iOS 26 but that was not checked.
- **The band is lopsided:** it spans both pages but the line sits only on the left, so the right half
  of the band is empty. Intended (a ruler is wider than the line), but a reviewer may read it as
  unbalanced.
- **Stroke weight:** 20 px at 1024 is "line art", not a literal hairline. It is about 1.2 px at a 60 px
  render (60/1024 = 0.06). Thinner strokes were not tried; they would drop below 1 px at 1x.

## Rebuild

```
assets/icon/render.sh      # icon.svg and alt/*.svg -> PNGs (light, dark, tinted) + previews
assets/icon/verify.py      # checks the shipped PNGs and writes preview/review-sheet.png
```

`icon.svg` is rendered with headless Chromium (Playwright), then `finalize.py` (Pillow) drops any
alpha, tags the PNG with the sRGB profile and asserts size and mode. The dark and tinted variants
re-colour the same geometry by overriding CSS classes (`bg`, `band` = fills; `ink`, `dim` = strokes)
from the `LIGHT` / `DARK` tables in `render.cjs`. Keep `LIGHT` in step with the defaults in `icon.svg`.
`verify.py` asserts mode RGB, 1024x1024, an ICC profile, four identical corners (full bleed) and no pure
black or white pixel, prints the contrast figures above, and builds the review sheet (each variant at
60 and 120 px, masked with an approximation of the iOS corner shape, on light, mid-grey and dark
backdrops; the backdrops are preview-only colours).

Needs node, python3 with Pillow, and a Playwright Chromium. Defaults:
`NODE_PATH=web-reference/node_modules` (override with `PW_MODULES`) and
`PLAYWRIGHT_BROWSERS_PATH=/mnt/storage/dev/tools/pw-browsers`. `web-reference/` is git-ignored,
so on another machine run `npm i playwright` somewhere and point `PW_MODULES` at it.

The render is deterministic: a second full `render.sh` run reproduced all three shipped PNGs with
identical sha256. `finalize.py` pins the date in the embedded sRGB profile header, which was the only
thing that varied between runs.

## Alternates (`alt/`, not wired into the catalog)

- `A-fuller-page.svg`: the same book with eight faint `#C9BDA0` lines (1.70:1) around the ink line.
  More "page of text", but busy and striped at 60 px.
- `B-lighter-band.svg`: the shipped icon with the contract's lighter band `#E6DCC2`. The band is
  nearly invisible at 60 px.

The old espresso-book alternates (B single page, C ruler overlay) were deleted; they belonged to the
previous direction.

## Tools actually used (this run)

- **Chromium via Playwright, Pillow**: all rendering and verification of the shipped PNGs.
- **Hand-written SVG**: the artwork and both alternates. No AI-generated imagery anywhere.
- **Adobe (MCP connector)**:
  - `adobe_mandatory_init` worked. Its routing document states that text-to-image, generative fill
    and other generative AI are **not available** in this environment (only `image_generative_expand`
    outpainting is). So **no Firefly concept exploration was possible, and none was done**.
    Vectorising is available (`image_vectorize`) but would only trace a raster of art that already
    exists as SVG, so it was not used.
  - `create_visual_design_express_skill` and `html_export_readiness_skill` were called with no
    arguments and each returned only a session id, no playbook text. The readiness check was therefore
    **not** run against the HTML.
  - `export_html_to_express` was called once with `concept-sheet.html` (one 1600x900 slide: the icon in
    light, dark and tinted at 300 px). It succeeded and created a new Express document:
    `urn:aaid:sc:AP:2c0335f0-eaa5-4842-871f-73b5c1a51baa`, editor link
    https://new.express.adobe.com/id/urn:aaid:sc:AP:2c0335f0-eaa5-4842-871f-73b5c1a51baa?referrer=claude&intent=export_html_to_express&sdid=CMR41ZGB
    The importer's returned structure has every tile, band and path at the expected position and
    stroke width (the new SVG has no transforms, so last run's crop bug does not apply). **The document
    was not opened or visually inspected in Express.** Text is Georgia and Arial, which the importer
    mapped to Georgia-Bold and ArialMT; both are placeholders, not the app's fonts (Adobe Fonts are
    for marketing only and are never embedded in the app).
  - The two Express documents from the previous run
    (`urn:aaid:sc:AP:a0d1948b-5e70-40e0-a5dc-ceb42fac7a64` and the superseded
    `urn:aaid:sc:AP:d8c2f0db-9918-4617-b408-c184c343f3c9`) still show the old espresso icon. No delete
    tool exists in this connector set and none was used; ignore them.
- **Figma**: not used. The main file (`be00zdrpIVzzQCDzI8Ebr0`) belongs to another agent and no
  separate "Dyslexia Read Icon" file was created.

`express/concept-sheet.html` is exactly what was exported; `express/gen_express_html.py` regenerates it
from `render.cjs` and the SVGs (the importer ignores `<style>`, so classes become attributes).

## Unverified until macOS CI

The asset catalog was written by hand to match Xcode 16 output and checked only as valid JSON with every
referenced file present. It has not been run through `actool` or Xcode on this Linux box. Check on the
first CI build that the App Icon shows in all three appearances (and how Xcode 26 / iOS 26 frames the
flat cream tile) and that the launch screen picks up `LaunchBackground`. An Icon Composer `.icon`
(layered) asset for iOS 26 is a possible later step; this run did not attempt one.
