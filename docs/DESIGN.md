# Design: "Nordic reader"

Figma file: https://www.figma.com/design/be00zdrpIVzzQCDzI8Ebr0 (file key `be00zdrpIVzzQCDzI8Ebr0`, name "Dyslexia Read").
Written by agent "figma2" on 2026-12-03 against `docs/CONTRACT.md` and `docs/CONTRACT-R2.md` (R2 wins).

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

| Page (id) | Frame | Node ID |
|---|---|---|
| Foundations (`35:67`) | Foundations board: 4 theme palettes with hex and contrast ratios, type specimen, spacing scale, glass note | `51:2` |
| Components (`3:2`) | Components board (all components below) | `41:43` |
| iPhone screens (`0:1`), 440 x 956 (6.9 in) | 01 Onboarding: pick a starting point (preset rows + illustration) | `44:67` |
| | 02 Library (typographic list, progress ticks) | `44:119` |
| | 03 Reader: soft cream, grey bar (about 45 characters per line) | `46:115` |
| | 04 Reader: soft dark, gentle focus (35% dim, outside the active line) | `46:184` |
| | 05 Reader: Oat, spoken-word highlight (`Theme/speak` tint on one word, Pause state) | `46:254` |
| | 06 Settings (long, sectioned), 440 x 3017 | `48:219` |
| | 07 Find my fastest font: passage and question | `49:309` |
| | 08 Find my fastest font: results | `49:349` |
| | 09 Library, empty | `44:182` |
| iPad screens (`35:68`), 1032 x 1376 (13 in) | 10 iPad reader: soft cream, grey bar, 20 pt, centred 460 pt column | `50:17` |
| Illustrations (`35:69`) | Illustrations board; components `IllustrationOnboarding` `43:2`, `IllustrationEmptyLibrary` `43:3`, `IllustrationFinish` `43:4` | `35:71` |
| Store art (`35:70`) | Store 6.9in 1 reading page / 2 grey bar / 3 soft dark / 4 settings / 5 listen (1320 x 2868) | `53:2` `53:53` `53:89` `53:126` `53:370` |
| | Store 13in iPad 1: one calm column (2064 x 2752) | `53:406` |

Reader text is the opening of the Alice excerpt, copied verbatim from `Samples.swift`. Calibration passage is `p2` from
`CalibrationPassages.swift`. The Library shows the three built-in samples plus one pasted text, "A rainy day in
Vancouver". All content is English with US/Canada neutral wording.

## Variables (names to use in code; the Theme variables carry iOS and WEB code syntax)

**Primitives** (1 mode, 36 colours, hidden from pickers): `cream/*`, `oat/*`, `softDark/*`, `warmDark/*`, each with
`bg text muted surface bar speak accent accentText border`.

**Theme** (colour, 4 modes in this order: Soft cream, Oat, Soft dark, Warm dark). Aliases to the primitives:
`bg text muted surface bar speak accent accentText border`. Code syntax: `theme.<name>`; `border` maps to
`theme.borderColor`. Hex values are exactly those in `CONTRACT-R2.md` section 3 and `Theme.swift`:

| | bg | text | muted | surface | bar | speak | accent | accentText | border |
|---|---|---|---|---|---|---|---|---|---|
| Soft cream | F8F4EA | 1F1F1F | 4F4A41 | F0EADD | E6DCC2 | EBD9A8 | 6B4423 | F8F4EA | 827D74 |
| Oat | EFE8D8 | 1F1F1F | 4A453D | E6DECB | DACDAE | E1CD98 | 5B3A1E | EFE8D8 | 7C766C |
| Soft dark | 222222 | D4D4D4 | B3B3B3 | 2C2C2C | 3A3A3A | 4B4B52 | D9C7A0 | 222222 | 888888 |
| Warm dark | 2A2622 | D8D0C4 | B5ADA1 | 34302B | 443E37 | 574B3B | D9C7A0 | 2A2622 | 8B857B |

`border` is computed exactly as the app does, `Contrast.mix(muted, bg, 0.7)` (rounding checked against `Contrast.mix`).
Measured contrast (also written on the Foundations page): text on bg 15.0 / 13.5 / 10.7 / 9.8; muted on bg 8.0 / 7.8 /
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
- **Spelling.** Strings follow the code's labels where they exist ("Grey bar", "Gentle focus") and US spelling for
  new text ("Page color"). The i18n agent should pick one English variant (en-US vs en-CA) for the catalog source.
- **Reader bar width.** Five controls at 76.8 pt each (392 pt bar) with 13 pt labels. Translations such as German or
  Finnish will be longer: allow `.lineLimit(2)` and `.minimumScaleFactor(0.85)`, never truncate with an ellipsis.
- **Settings is the only long screen** (3017 pt tall, scrolls). The reader, onboarding, library and calibration are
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

## What was exported where
| Path | What |
|---|---|
| `DyslexiaRead/Resources/Assets.xcassets/Illustration{Onboarding,EmptyLibrary,Finish}.imageset/` | SVG + Contents.json |
| `assets/figma/illustrations/` | the same three SVGs |
| `assets/figma/svg-src/` | hand-written source SVGs |
| `assets/figma/screens/01..10-*.png` | the ten screen frames, 1x (440 x 956, settings 440 x 3017, iPad 1032 x 1376), opaque RGB |
| `assets/store/iphone-6.9in-{1..5}-*.png` | 1320 x 2868, opaque RGB, no alpha (checked with Pillow) |
| `assets/store/ipad-13in-1-one-column.png` | 2064 x 2752, opaque RGB |

Store captions (Literata Regular 104 px on a soft cream ground, screens from the same Figma frames scaled 2.4x with a
132 px corner radius and a 2 px hairline): "Text that sits calmly on the page.", "A soft bar keeps your place.", "A soft
dark page for the evening.", "Tune the page in small steps.", "Listen while you follow along."; iPad: "One calm
column, about 45 characters a line." Captions make no medical claims. Shot 4 is the top of Settings with the lower
sections removed from the clone so the home indicator does not cut a row.

Adobe: `adobe_mandatory_init` succeeded, but no Adobe tool was used for the art. Its processing tools take presigned URLs
or asset IDs, and local files on this Linux machine can only be added through a file picker on the user's own computer,
so there was no way to hand it the Figma exports. Compositing and lettering were done in Figma. Adobe Fonts were not
used; the captions are in Literata (OFL).
