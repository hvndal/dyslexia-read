# App icon and launch assets

Everything here is the source for `DyslexiaRead/Resources/Assets.xcassets` (the three `Illustration*.imageset`
folders in the same catalog belong to the figma agent, not to this folder).
Direction: `docs/CONTRACT-R3.md` section 1 (cream white, the new default page) on top of `docs/CONTRACT-R2.md`
section 7 ("Nordic reader": ink-brown line art, lots of air).

## What ships

| File (in `Assets.xcassets`) | What it is |
|---|---|
| `AppIcon.appiconset/AppIcon.png` | 1024x1024, opaque sRGB, no alpha, square (iOS applies the mask). Default "any" appearance: cream-white `#FBF8F0` ground, a faint `#E6DCC2` inner border. |
| `AppIcon.appiconset/AppIcon-Dark.png` | Same geometry, espresso `#2A2622` ground, cream lines, **no** border. For the iOS 18+ Dark appearance. Byte-identical to the previous round. |
| `AppIcon.appiconset/AppIcon-Tinted.png` | Same geometry in neutral greys (the Dark look converted to luma), **no** border. For the iOS 18+ Tinted appearance. Byte-identical to the previous round. |
| `AppIcon.appiconset/Contents.json` | Xcode 16 format: one `universal` / `platform: ios` / `1024x1024` entry per appearance (`luminosity` = `dark`, `tinted`). Unchanged. |
| `LaunchBackground.colorset` | Light `0xFBF8F0` (= `Theme.creamWhite` bg, was `0xF8F4EA`), dark `0x222222`. Used by `UILaunchScreen.UIColorName` in `project.yml`. |
| `AccentColor.colorset` | Light `0x6B4423` (oak, = every light theme's accent), dark `0xD9C7A0` (sand). Already correct, not changed. Used by `ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME`. |

All three icon PNGs are fully opaque: the App Store rejects an alpha channel on the 1024 icon. The dark and
tinted variants are opaque by choice too; Apple's guidance leans towards a transparent background for the Dark
slot, so revisit if the system background looks wrong next to the artwork.

## The design

An open book drawn as two ink-brown (`#3A2A1A`) line pages on a cream-white ground. One quiet band (`#DACDAE`,
the reading-ruler idea) runs across the spread behind a single short ink line (the line being read). No text bars,
no letters, no fills on the pages, no gradients, no shadows, no pure white or black. Everything inked is one 20 px
stroke with round caps and joins, so it reads as one pen. The art spans about 76% of the width (x 124..900), well
inside the iOS corner mask. The book is unchanged from the previous round; this round changed the ground and added
the border.

Palette (light): ground `#FBF8F0`, ink `#3A2A1A`, band `#DACDAE`, inner border `#E6DCC2`.
Palette (dark): ground `#2A2622`, ink `#EDE5D3`, band `#47403A`. Palette (tinted): the dark palette in Rec. 709 luma
greys (ground `#272727`, ink `#E5E5E5`, band `#414141`).

### The inner border (new)

The cream-white tile is almost the same lightness as a white or light-grey wallpaper (`verify.py`: ground against
white 1.06:1, against iOS light grey `#F2F2F7` 1.05:1), so the previous review found it had no edge there. The fix is a
faint hairline ring in `#E6DCC2` (1.29:1 against the ground, calm, no texture, no gradient, no shadow):

- **Shape.** 10 px wide, centre line 44 px in from the file edge, with iOS-style continuous corners (229 px nominal
  radius, 60 % corner smoothing). It cannot sit on the file edge: the file is a full-bleed square, the mask would clip a
  ring there at the corners. `edge_path.py` prints the path that is pasted into `icon.svg` (`.edge`).
- **How well it follows the mask.** The real iOS mask is not on this machine. `edge_check.py` compares the shipped ring
  with three stand-ins for it. The ring centre line is 44.0 to 46.3 px inside a plain r = 229 rounded rectangle, 38.8 to
  45.1 px inside an n = 5 superellipse and 43.4 to 44.0 px inside the smoothed shape it was built from. So whichever
  stand-in is nearest Apple's curve, the gap stays within a few px at 1024, which is under 1 px at 180 px, the size a 60 pt
  icon really is on a 3x phone. The review sheets are drawn with two masks (`review-sheet.png` superellipse,
  `review-sheet-circle-mask.png` circle) and the ring looks even in both.
- **What was tried** (scratch renders on white, light grey, mid grey and dark wallpapers at 60, 120 and 180 px, two mask
  shapes): no ring (`alt/C-no-edge`), inset 32 / 44 / 56 px, width 10 / 14 px (`alt/D-heavier-edge`) and a darker
  `#DACDAE` ring. 32 px hugs the edge but the gap varies more with the mask; 56 px reads as a separate frame rather than an
  edge; 14 px and the darker colour define the edge better on white but start to look like a drawn frame. 44 px, 10 px,
  `#E6DCC2` (the colour the brief gave) is the calmest one that still outlines the tile at 120 and 180 px, so that is what
  ships. Alternates C and D are kept if the owner wants a different trade-off.
- **Light icon only.** `render.cjs` sets `edge` to `none` for dark and tinted, which keeps those two PNGs exactly as they
  were (same sha256 as before this round). Their tile is weak against a dark wallpaper (see the critique); a matching faint
  ring is a one-line change in `DARK` but was not tried.

### Choices that go beyond the contract text

- **Band is `#DACDAE`, not the cream-white theme bar `#E9DFC6`.** `#E9DFC6` is only 1.25:1 against the ground and almost
  disappears at 60 px (`alt/B-lighter-band.png`). `#DACDAE` (the oat theme's bar) is 1.48:1 on the new ground and still
  reads as a quiet band. The ink carries the icon.
- **Tinted is derived from the Dark palette, not the Light one.** iOS tints by luminance (lighter = more tint). Greys of
  a cream ground would be a near-white slab; a dark-grey ground with light lines tints the way Apple's templates do. This
  is reasoning about the documented behaviour, not something seen on a device. It is also why the tinted variant has no
  border: a ring lighter than the ground would become a tinted outline.

Measured contrast (WCAG 2.x, `verify.py`): light ink on ground 13.0:1, ink on band 8.7:1, band on ground 1.48:1
(deliberately soft), border on ground 1.29:1. Dark ink on ground 12.0:1, band on ground 1.47:1. Tinted ink on ground
11.9:1, band on ground 1.46:1. The darkest light-icon colour is the ink `#3A2A1A` and the lightest is the ground
`#FBF8F0`. No pixel is `0x000000` or `0xFFFFFF` in any variant (checked).

## Critique (looked at the 1024 files, 60 / 120 / 180 px renders and `preview/review-sheet.png`)

- **Reads at 60 px:** yes as "an open book". The two page outlines and the gutter survive, the band is a pale bar
  (a touch stronger than before because the ground is lighter) and the single ink line shrinks to a short dash. Calm,
  nothing is speckled, which suits a visual-snow audience.
- **The border does not help at 60 px.** It is 0.6 px thick there and effectively invisible. On a pure white wallpaper the
  60 px icon is only a warm-tinted square (1.06:1). At 120 and 180 px, the sizes that matter on a phone, the ring is visible
  and outlines the tile on white and on light grey. It is a hint of an edge, not a firm one: a near-white tile will always
  sit quietly on a white wallpaper, that is the price of "whiter".
- **The "whiter" change itself is small.** `#F8F4EA` to `#FBF8F0` is 3 to 6 levels per channel. Side by side it is hard to
  tell apart from the old ground; most of what you see in the new icon is the ring. That follows from the contract (cream
  white, never pure white), not from a mistake.
- **The ring adds a little decoration.** It reads slightly like a card or photo frame, and it adds a third tone to an icon
  that was two inks and one band. It stays calm, but it is not as pure as the version without it (`alt/C-no-edge`). iOS 26
  may add its own rim highlight on top; how the two combine was not seen.
- **Is it too empty / generic?** Somewhat. It is a clean open-book glyph; the band and line are what make it "a reader with a
  ruler", and at 60 px those are the weakest part. If it feels anonymous in review the fix is a stronger band, not more
  lines: `alt/A-fuller-page.png` (eight faint lines) turns busy and striped at small sizes, the high-frequency texture this
  app avoids elsewhere.
- **The band is lopsided:** it spans both pages but the line sits only on the left, so the right half of the band is empty.
  Intended (a ruler is wider than the line), but a reviewer may read it as unbalanced.
- **Dark and tinted tiles on a dark wallpaper have almost no edge** (1.13:1 and 1.14:1 against `#1C1C1E`). Unchanged by
  request, and the same as before this round, but it is the weakest case in the set now that the light icon has an outline.
- **Stroke weight:** 20 px at 1024 is "line art", not a literal hairline. About 1.2 px at 60 px, 3.5 px at 180 px. Thinner
  strokes were not tried; they would drop below 1 px at 1x.

## Rebuild

```
assets/icon/render.sh      # icon.svg and alt/*.svg -> PNGs (light, dark, tinted) + previews
assets/icon/verify.py      # checks the shipped PNGs, prints contrast figures, writes preview/review-sheet*.png
assets/icon/edge_check.py  # how evenly the border follows three stand-ins for the iOS mask
assets/icon/edge_path.py   # prints the border path for a given inset (already pasted into icon.svg)
```

`icon.svg` is rendered with headless Chromium (Playwright), then `finalize.py` (Pillow) drops any alpha, tags the PNG with
the sRGB profile and asserts size and mode. The dark and tinted variants re-colour the same geometry by overriding CSS
classes (`bg`, `band` = fills; `ink`, `dim`, `edge` = strokes) from the `LIGHT` / `DARK` tables in `render.cjs`; `edge:
none` hides the border. Keep `LIGHT` in step with the defaults in `icon.svg`. `verify.py` asserts mode RGB, 1024x1024, an
ICC profile, four identical corners (full bleed), no pure black or white pixel, the border pixel present in the light icon
and absent in dark and tinted, prints the contrast figures above plus ground-against-wallpaper ratios, and builds two
review sheets (each appearance at 60, 120 and 180 px, masked, on white, light-grey, mid-grey and dark backdrops; the
backdrop colours are preview-only, and white is used there only because it is the worst case for the pale tile).

Needs node, python3 with Pillow and numpy, and a Playwright Chromium. Defaults: `NODE_PATH=web-reference/node_modules`
(override with `PW_MODULES`) and `PLAYWRIGHT_BROWSERS_PATH=/mnt/storage/dev/tools/pw-browsers`. `web-reference/` is
git-ignored, so on another machine run `npm i playwright` somewhere and point `PW_MODULES` at it.

The render is deterministic: two consecutive full `render.sh` runs this round produced identical sha256 for all nine PNGs
(three icons, two previews, four alternates). `finalize.py` pins the date in the embedded sRGB profile header, which was
the only thing that varied between runs.

## Alternates (`alt/`, not wired into the catalog; all on the new ground, generated from `icon.svg`)

- `A-fuller-page.svg`: eight faint `#C9BDA0` lines (1.76:1) around the ink line. More "page of text", but busy and striped
  at small sizes.
- `B-lighter-band.svg`: the band in the cream-white theme bar `#E9DFC6` (1.25:1). Nearly invisible at 60 px.
- `C-no-edge.svg`: the ground change alone, no border. What the icon is without the edge treatment.
- `D-heavier-edge.svg`: the border at 14 px instead of 10 px. Firmer outline on white, more like a frame.

## Tools actually used (this run)

- **Chromium via Playwright, Pillow, numpy**: all rendering, verification and geometry checks. Hand-written SVG for the
  artwork and the alternates. No AI-generated imagery anywhere.
- **Adobe (MCP connector)**:
  - `adobe_mandatory_init` was called first and worked. Its routing document again says that text-to-image, generative fill
    and other generative AI are **not available** in this environment (only `image_generative_expand` outpainting is), so no
    Firefly exploration was possible and none was done. `image_vectorize` is listed as available but would only trace a raster
    of art that already exists as SVG.
  - **Nothing else from Adobe was used, on purpose.** For a hand-authored three-colour SVG there was no step where an Adobe
    tool beat Chromium plus Pillow, and exporting to Express would only add one more document to the owner's Adobe account:
    this connector has no delete tool, and the documents from earlier rounds
    (`urn:aaid:sc:AP:2c0335f0-eaa5-4842-871f-73b5c1a51baa`, `urn:aaid:sc:AP:a0d1948b-5e70-40e0-a5dc-ceb42fac7a64`,
    `urn:aaid:sc:AP:d8c2f0db-9918-4617-b408-c184c343f3c9`) are already stale: they show the previous icons, not this one.
    Ignore them. `express/concept-sheet.html` was regenerated for the new icon (`express/gen_express_html.py`; light icon
    with its border, dark, tinted, on a light-grey slide) and checked by screenshotting it in Chromium, but it was **not**
    exported or opened in Express. If you want it in Express, export that file with `export_html_to_express`; the generator
    drops the border element in the dark and tinted tiles because the importer ignores `<style>`.
- **Figma**: not used. The main file (`be00zdrpIVzzQCDzI8Ebr0`) belongs to another agent and no separate icon file was created.

## Unverified until macOS CI

The asset catalog was written by hand to match Xcode 16 output and checked only as valid JSON with every referenced file
present and the colour values read back. It has not been run through `actool` or Xcode on this Linux box. Check on the first
CI build that the App Icon shows in all three appearances (and how Xcode 26 / iOS 26 frames the flat cream tile together
with the border) and that the launch screen picks up `LaunchBackground`. The border geometry was checked against stand-ins
for the iOS mask, not Apple's real one. How the tinted appearance renders is reasoning, not observation. An Icon Composer
`.icon` (layered) asset for iOS 26 is a possible later step; this run did not attempt one.
