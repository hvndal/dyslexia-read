# Design: "Nordic reader"

Figma file: https://www.figma.com/design/be00zdrpIVzzQCDzI8Ebr0 (file key `be00zdrpIVzzQCDzI8Ebr0`, name "Dyslexia Read").
Written by agent "figma2" on 2026-12-03 against `docs/CONTRACT.md` and `docs/CONTRACT-R2.md`; revised by "figma3" on 2026-12-04
against `docs/CONTRACT-R3.md` (R3 wins): five themes with Cream white as the default, comfort-filter variants, the new screens,
the app name Lagom (store name "Lagom: Reading Aid") and the localized store screenshots.

The file is variable-driven. A scripted audit of every page found **0 solid fills or strokes that are not bound to a
variable** (so no pure white or black can leak in) and only three font families in use: Literata, Atkinson Hyperlegible
and Lexend (Lexend only where a reading sample or the calibration passage needs it).

## Direction in one paragraph
Calm, airy, typographic: a well-set paperback, not a dashboard. Literata (serif) for titles, Atkinson Hyperlegible for
every label and control. Sentence case, left aligned, 8 pt grid, 24 pt screen margins (56 pt on iPad), 32 pt between
sections. Hairlines instead of boxes. No shadows, no gradients, no transitions. One accent (oak brown on light, sand on
dark). The only filled shapes are the page itself, the reading bar, the spoken-word tint, the primary button and one
quiet panel style (theme chips: 10 pt radius, 1 pt outline). Selected state is always a bold label plus a labelled check,
never colour alone. Every control carries a text label; icons only sit next to a label.

## Pages and frames (node IDs)

Screens sit in named **sections** on each page (sections are layout only; the frames inside are what gets exported).

| Page (id) | Frame | Node ID |
|---|---|---|
| Foundations (`35:67`) | Foundations board: 7 Theme modes with hex and contrast ratios, type specimen, spacing scale, glass note | `51:2` |
| Components (`3:2`) | Components board (all components below) | `41:43` |
| iPhone screens (`0:1`), 440 x 956 (6.9 in) | 01 Onboarding: "Comfortable reading starts here" (neutral headline, preset rows + illustration) | `44:67` |
| | 02 Library | `44:119` |
| | 03 Reader: Cream white, gray bar (about 45 characters per line) | `46:115` |
| | 04 Reader: Soft dark, gentle focus (35% dim outside the active line) | `46:184` |
| | 05 Reader: Oat, spoken-word highlight | `46:254` |
| | 06 Settings (long, sectioned), 440 x 3566 | `48:219` |
| | 07 Find my fastest font: passage and question | `49:309` |
| | 08 Find my fastest font: results | `49:349` |
| | 09 Library, empty | `44:182` |
| | **11 Reader: comfort filter on, Cream white** (mode "Comfort: cream white") | `114:430` |
| | **12 Reader: comfort filter on, Soft dark** (mode "Comfort: soft dark") | `114:502` |
| | **13 Settings: Comfort filter section**, 440 x 1551 | `98:696` |
| | **14 Reader: Word card** (press and hold: large word, split, "Say it again", "Close") | `118:500` |
| | **15 Reader: first-use hint** ("Press and hold a word to hear it") | `118:581` |
| | **16 Paste text** ("Listen now", "Fetch from link (online)") | `119:572` |
| | **17 Library with "Links waiting"** ("Fetch text (online)", "Remove", Facebook note) | `119:617` |
| | **18 Share extension: text saved** | `122:589` |
| | **19 Share extension: link saved** (copy is provisional until the extension code lands) | `122:606` |
| iPad screens (`35:68`), 1032 x 1376 (13 in) | 10 iPad reader: Cream white, gray bar, 20 pt, centred 460 pt column | `50:17` |
| | 21 iPad reader: comfort filter on | `127:26` |
| | 22 iPad reader: listening, Oat | `127:105` |
| | 23 iPad share extension: text saved | `127:204` |
| Illustrations (`35:69`) | Illustrations board; components `IllustrationOnboarding` `43:2`, `IllustrationEmptyLibrary` `43:3`, `IllustrationFinish` `43:4` (unchanged this round) | `35:71` |
| Store art (`35:70`) | 35 store frames, see "Store screenshots" below | sections `130:1004`..`130:1015`, `129:1010`, `129:1011` |

Screen 13 and the Word card show the comfort filter and the word card as the contract describes them. The comfort-filter
copy is the hint from CONTRACT-R3 section 2; the only mentions of "medical" are the required "Not a medical treatment"
disclaimer (checked with a scripted text search of the page: no condition names anywhere).

Reader text is the opening of the Alice excerpt, copied verbatim from `Samples.swift`. Calibration passage is `p2` from
`CalibrationPassages.swift`. The Library shows the three built-in samples plus one pasted text, "A rainy day in
Vancouver". All content is English with US/Canada neutral wording.

## Variables (names to use in code; the Theme variables carry iOS and WEB code syntax)

**Primitives** (1 mode, 55 variables incl. `creamWhite/*`, `comfortCreamWhite/*`, `comfortSoftDark/*`, hidden from pickers): `cream/*`, `oat/*`, `softDark/*`, `warmDark/*`, each with
`bg text muted surface bar speak accent accentText border`.

**Theme** (colour, **7 modes** in this order: **Cream white (default)**, Soft cream, Oat, Soft dark, Warm dark, then the two
comfort-filter variants **Comfort: cream white** and **Comfort: soft dark**). Aliases to the primitives:
`bg text muted surface bar speak accent accentText border`. Code syntax: `theme.<name>`; `border` maps to
`theme.borderColor`. Hex values are exactly those in `CONTRACT-R3.md` section 1 and `Theme.swift`:

| | bg | text | muted | surface | bar | speak | accent | accentText | border |
|---|---|---|---|---|---|---|---|---|---|
| **Cream white** | FBF8F0 | 1F1F1F | 4F4A41 | F3EEE2 | E9DFC6 | EEDDB0 | 6B4423 | FBF8F0 | 837E76 |
| Soft cream | F8F4EA | 1F1F1F | 4F4A41 | F0EADD | E6DCC2 | EBD9A8 | 6B4423 | F8F4EA | 827D74 |
| Oat | EFE8D8 | 1F1F1F | 4A453D | E6DECB | DACDAE | E1CD98 | 5B3A1E | EFE8D8 | 7C766C |
| Soft dark | 222222 | D4D4D4 | B3B3B3 | 2C2C2C | 3A3A3A | 4B4B52 | D9C7A0 | 222222 | 888888 |
| Warm dark | 2A2622 | D8D0C4 | B5ADA1 | 34302B | 443E37 | 574B3B | D9C7A0 | 2A2622 | 8B857B |
| Comfort: cream white | E9E0D8 | 1F1F1F | 4F4A41 | E3D7CD | DBCCB6 | DFCAA5 | 6B4423 | FBF8F0 | 7D776E |
| Comfort: soft dark | 252121 | D4D4D4 | B3B3B3 | 2F2B2A | 3E3938 | 504A4D | D9C7A0 | 222222 | 888787 |

**Comfort modes** are what `Theme.applying(ComfortFilter())` should produce with the defaults (rose tint 0xE9B8B0 at 16%,
dim 6% on light themes): bg, surface, bar and speak are mixed toward the tint and then dimmed, while text, muted, accent and
accentText stay as in the base theme. Figma computed them as `mix(base, 0xE9B8B0, 0.16)` times 0.94 for the light theme; on
Soft dark the tint is scaled to the dark page and dim is ignored. If Swift rounds differently by one hex step, the Swift
output wins and these two modes should be re-synced. The grain (3% opacity, static) is indicated on frames 11, 12, 21 and
13 as a faint dot texture and the gentle focus band as the dimmed lines outside the active line.

Cream white is never pure white (`FBF8F0`): text on bg 15.5:1, so the glare is lower than the 21:1 of black on white.
The Foundations board lists the measured ratios for all seven modes.

`border` is computed exactly as the app does, `Contrast.mix(muted, bg, 0.7)` (rounding checked against `Contrast.mix`).
Measured contrast for the four older themes (the Foundations page now lists all seven modes): text on bg 15.0 / 13.5 / 10.7 / 9.8; muted on bg 8.0 / 7.8 /
7.6 / 6.8; text on bar 12.1 / 10.5 / 7.7 / 6.9; text on speak 11.8 / 10.5 / 5.8 / 5.6; accentText on accent 7.7 on Soft
cream; dimmed text at 35% 4.9 / 4.8 / 5.4 / 5.1 (so 0.35 stays under each theme's `maxDimAlpha`).

**Spacing** (1 mode): `space/1..16` = 4, 8, 12, 16, 20, 24, 32, 40, 48, 64 (`space/14` = 56), `space/section` = 32,
`size/phone-margin` 24, `size/pad-margin` 56, `size/touch-min` 44, `size/hairline` 0.5, `size/stroke` 1,
`size/stroke-strong` 2, `size/progress-tick` 2, `size/reader-column-phone` 392, `radius/sm` 8, `radius/panel` 10,
`radius/pill` 999.

**Type** (1 mode): families `font/title` = Literata, `font/label` = Atkinson Hyperlegible, `font/reader/*`;
`title/{large,screen,section,list}/{size,lineHeight}` = 34/42, 28/36, 22/30, 20/28; `label/*` = headline 17/22,
body 17/22, callout 16/21, subhead 15/20, footnote 13/18; `reader/size/{phone,pad,default}` = 17, 20, 20;
`reader/lineHeightMultiple` 1.6, `reader/letterEm` 0.05, `reader/wordSpacingEm` 0.16, `reader/cpl` 45.
Text styles (bound to these variables): `Title/Large|Screen|Section|List` (Literata Regular), `Label/Headline` and
`Label/Footnote bold` (Atkinson Bold), `Label/Body|Callout|Subheadline|Footnote` (Atkinson Regular), and
`Reader/Atkinson/17|20`, `Reader/Lexend/17`, `Reader/Literata/17`. Only Regular and Bold are used because those are the
only weights the app bundles. Suggested `ChromeFont` helpers: `serifTitle(.largeTitle|.title|.title2|.title3)` =
Title/Large, Screen, Section, List sizes; `label(.headline|.body|.callout|.subheadline|.footnote)` = the Label styles.

## Components (page Components)
`StatusBar/iPhone` `41:46`, `Home indicator` `41:58` (decorative stand-ins for system chrome), `Glass pill`
`41:71` (Kind = Back, Add, Text; 44 pt tall), `Reader bar` `41:116` (Speaking = Off, On), `Preset row` `42:16`
(Selected = No, Yes), `Library row` `45:142` (Progress = 0%, 14%, 62%, 100%), `Option row` `42:41`, `Toggle row` `42:62`
(State = Off, On; the state is also written as On / Off), `Button` `42:69` (Primary, Secondary), `Link row` `42:71`.

## Liquid Glass (drawn restrained, static)
Glass pill and reader bar: `Theme/surface` at 80% over a 16 pt background blur, 0.5 pt `Theme/border` hairline, pill
radius. No glow, no tint, no inner highlight, no shadow. Used only on: reader top pills (Library, Settings), the
reader bottom bar, the Library "Add text" button, the Settings and results "Done" buttons. These are exactly the places
`chromeGlass` is allowed. The fallback (iOS below 26, Reduce Transparency, or `settings.glassChrome == false`) is the
solid `surface` fill plus a 1 pt hairline; at design scale the two look nearly identical on a flat page, which is the
point. Note for builders: Figma drops the paint opacity of a variable-bound fill when a node is created or cloned. The
80% is set on the main components; some instances and clones may read as 100% surface. It only matters if text sits behind a
bar, which the reader layout never does.

## Reader numbers (important for the reader and settings agents)
Measured in Figma with Atkinson Hyperlegible, 5% letter spacing and the extra 0.16 em on spaces (Figma has no word
spacing, so the design sets the spaces at 21% letter spacing; the app does it with kerning on space characters).
Average character width: 8.67 pt at 17 pt, 10.20 pt at 20 pt.

| Column | Font size | Characters per line |
|---|---|---|
| iPhone 6.9 in, 392 pt column (440 - 2 x 24) | 16 / 17 / 18 / 20 | 48.1 / 45.2 / 42.7 / 38.4 |
| iPad 13 in, 460 pt column | 20 | 45 (the column is `45 x 10.2`) |

So **the contract default of 20 pt with `cpl = 45` cannot be met on an iPhone**: the column is clamped to 392 pt and
you get about 38 characters. The iPhone reader frames are therefore drawn at **17 pt** (about 45 characters; the
ragged right edge gives 42 on average, 46 at most across the page). The iPad frame is drawn at 20 pt with a 460 pt
column. Recommendation: default `sizePt` 17 on compact width, 20 on regular width, or let the reader report the
measured cpl (already planned) and say so in the Settings hint. Frame layer names say "about 45".
Reader geometry: page region starts 134 pt from the top (iPhone), line height 27.2 pt (1.6), paragraph gap 0.8 line, bar
and page indicator under the text, 64 pt glass bar 16 pt above the home-indicator zone.

## Decisions and things to know
- **Hairline colour.** Every rule is `Theme/border`, the same colour `Theme.borderColor` draws (`mix(muted, bg, 0.7)`),
  at 0.5 pt for separators and 1 pt for outlines. A lighter decorative rule would look airier, but the design stays
  faithful to the shipped helper. If the shell agent wants it lighter, add a `hairlineColor` and change `Theme/border`.
- **Progress tick.** Library row: a 1 pt `border` track with a 2 pt `accent` segment over it, no animation.
- **Spelling.** Strings follow the code's labels where they exist ("Gray bar" in en-US, "Gentle focus") and US spelling for
  new text ("Page color"). The i18n agent should pick one English variant (en-US vs en-CA) for the catalog source.
- **Reader bar width.** Five controls at 76.8 pt each (392 pt bar) with 13 pt labels. Translations such as German or
  Finnish will be longer: allow `.lineLimit(2)` and `.minimumScaleFactor(0.85)`, never truncate with an ellipsis.
- **Settings is the only long screen** (3566 pt tall after the comfort section was added, scrolls). The reader, onboarding, library and calibration are
  single screens, as the zero-motion rule requires.
- **Removed from the earlier run:** the two v1 "matte cream" frames (`6:2`, `6:44`) and the 13 v1 components on the
  Components page (boxy cards, 393 pt wide). The four variable collections were edited in place (modes renamed, values
  replaced, `Type scale` renamed `Type`, old Atkinson Bold title styles replaced by Literata).
- **Not done / out of scope:** the 6.5 in (1284 x 2778) store size listed in CONTRACT-R2 section 6 (the task asked for
  6.9 in and 13 in). No app-icon work here (icon agent). Screen PNGs are 1x because the export tool ignored its scale
  option; the store PNGs are full resolution.

## Illustrations
Source geometry: `assets/figma/svg-src/*.svg` (hand-written, 160 x 160 viewBox, 1.5 pt stroke, round caps and joins).
Imported into Figma with `createNodeFromSvg`, strokes bound to `Theme/muted`, converted to components, then **exported
from Figma as SVG** (`assets/figma/illustrations/*.svg`, identical to the imagesets). Single colour (`#4F4A41`, the
muted ink; the app tints it), no text, no clip path, no gradients. Dashes in the empty-shelf book are expanded to path
segments by Figma, which renders the same.

| Imageset | Drawing | Where |
|---|---|---|
| `IllustrationOnboarding` | open book with a bookmark ribbon | Onboarding |
| `IllustrationEmptyLibrary` | two stacked books on an empty shelf, dashed outline of the next book | Empty library |
| `IllustrationFinish` | a small leaf on a page | End of a text |

Each `Contents.json` has `preserves-vector-representation: true` and `template-rendering-intent: template`. Display at
160 x 160 pt (`LineIllustration` already caps the height at 160) so the stroke stays 1.5 pt; scaling it scales the stroke.

## Store screenshots (6.9 in iPhone and 13 in iPad)

Page **Store art** (`35:70`). 30 iPhone frames (1320 x 2868: 6 caption languages x 5 screens) and 5 iPad frames (2064 x 2752,
English). Frame names are `Store 6.9in <locale> NN: <name>` and `Store 13in en NN: <name>`. Sections group them for export:
`130:1004` en 01-03, `130:1005` en 04-05, `130:1006/1007` es, `130:1008/1009` fr, `130:1010/1011` de, `130:1012/1013` it,
`130:1014/1015` pt-BR, `129:1010` iPad 01-03, `129:1011` iPad 04-05.

| Screen | Frame (en 6.9 in) | iPad (en) | Content |
|---|---|---|---|
| 01 reading-page | `125:977` | `128:908` | Reader, Cream white |
| 02 gray-bar | `125:1050` | `128:1012` | Reader with the gray bar |
| 03 comfort-filter | `125:1123` | `128:1092` | Reader, Comfort: cream white |
| 04 listen | `125:1197` | `128:1197` | Reader, Oat, spoken word, Pause state |
| 05 share | `125:1270` | `128:1301` | Share extension: "Saved. Open the app to read." |

Other locale frames: es `126:153 225 298 372 445`, fr `126:466 538 611 685 758`, de `126:779 851 924 998 1071`,
it `126:1092 1164 1237 1311 1384`, pt-BR `126:1405 1477 1550 1624 1697`.

Every frame has a layer `Caption` (Literata, a large line at the top), a layer **`brand`** (bottom left, "Lagom", Literata, 85%
opacity) and a layer **`store-url`** (bottom right, `{{STORE_URL}}`, 32 px, 35% opacity). `assets/store/README.md` explains how to
swap them. Captions are the five lines in `appstore/metadata/<locale>/screenshot_captions.txt` written by the aso agent (they
were already there; nothing was invented). No caption names or implies a condition. Screen content (the Alice excerpt) stays
English in every locale.

## What was exported where
| Path | What |
|---|---|
| `DyslexiaRead/Resources/Assets.xcassets/Illustration{Onboarding,EmptyLibrary,Finish}.imageset/` | SVG + Contents.json (unchanged this round) |
| `assets/figma/illustrations/`, `assets/figma/svg-src/` | the same three SVGs and their source |
| `assets/figma/screens/01..19-*.png`, `21..23-*.png` | 22 screen frames at 1x (440 x 956; 06 is 440 x 3566, 13 is 440 x 1551; iPad 1032 x 1376), opaque RGB. There is no screen 20. |
| `assets/store/<locale>/NN-name.png` | `en es fr de it pt-BR`: 1320 x 2868, opaque RGB, five files each (`01-reading-page`, `02-gray-bar`, `03-comfort-filter`, `04-listen`, `05-share`) |
| `assets/store/en/ipad/NN-name.png` | 2064 x 2752, opaque RGB, five files |
| `assets/store/README.md` | how to swap the `brand` and `store-url` layers |

The five first-round PNGs in `assets/store/` root (soft-cream "iphone-6.9in-*" and the single iPad file) were removed: they showed
the old four-theme look and no app name.

Checks run on the exported store PNGs: size and mode (all RGB, none with alpha), and a pixel count for `#FFFFFF` and `#000000`
(none in any file). I looked at contact sheets of the English set, a mixed-language set and the iPad set; no clipped captions or
overlaps were visible at that size.

Adobe: the Adobe Express tools were not used. The lettering and compositing were done in Figma with the Literata font, and the
Adobe processing tools take presigned URLs or asset IDs, which local files on this Linux machine cannot supply.

## Known gaps
- Screen 19 (link saved) and the share-extension copy are provisional until the extension code lands.
- The comfort-mode hex values are computed in Figma; confirm them against `Theme.applying` once DRCore output is checked.
- The four Section backgrounds on the iPhone page use Figma's default white fill (layout containers only, never exported).
- The 6.5 in (1284 x 2778) store size from CONTRACT-R2 is still not made.
