# Design: "Nordic reader"

Figma file: https://www.figma.com/design/be00zdrpIVzzQCDzI8Ebr0 (file key `be00zdrpIVzzQCDzI8Ebr0`, name "Dyslexia Read").
Written by agent "figma2" on 2026-12-03 against `docs/CONTRACT.md` and `docs/CONTRACT-R2.md`; revised by "figma3" on 2026-12-04
against `docs/CONTRACT-R3.md` (R3 wins); updated by "figma7" on 2026-12-05 for `docs/CONTRACT-R4.md` (see the R4 section first).
R3 brought five themes with Cream white as the default, comfort-filter variants, new screens and the app name Lagom;
R4 adds Peach, 21 pt relaxed text, the listening band, Back 5 s, Look up, Where was I?, Lagom Plus, Labs, an iPhone Duo spread and
a new six-screen store set.

The file is variable-driven. A scripted audit of every page found **0 solid fills or strokes that are not bound to a
variable** (so no pure white or black can leak in) and only three font families in use: Literata, Atkinson Hyperlegible
and Lexend (Lexend only where a reading sample or the calibration passage needs it).


## CONTRACT-R4 update (agent "figma7", 2026-12-05)

R4 wins over everything below where they differ. Brand **Lagom**, store name "Lagom: Reading Aid".

**Variables changed.** Theme collection has an 8th mode **Peach** (`144:0`), aliasing new primitives `peach/*`
(values = `Theme.peach` in `Theme.swift`; border = `mix(muted, bg, 0.7)` = 7C6E5E). Measured: text on bg 12.9:1, muted on
bg 7.7, text on bar 10.4. Type collection: `reader/size/default` and `reader/size/phone` 21, `reader/lineHeightMultiple` 1.65,
`reader/letterEm` 0.06 (the relaxed preset), new `reader/paragraphSpacing` 1.2 (in line heights).

**Reader at R4 defaults.** 21 pt Atkinson Hyperlegible, relaxed spacing: letter spacing 6%, spaces at 22% (Figma has no word
spacing), line height 34.65 pt, paragraph gap 41.6 pt (1.2 lines). On the 392 pt iPhone column this gives about 31-34
characters per line; iPad uses a 560 pt column (about 47). Lines are separate text nodes broken greedily with measured
widths, so the gray bar, sentence band and word mark sit on real line geometry.

**Reader bar.** New variant `Speaking=Listening` (`145:2`) in the Reader bar set: Previous, **Back 5 s**, Pause, Speed
(shows "1.0×"), Next. Five 77 pt slots; leave room for longer translations (`lineLimit(2)`, `minimumScaleFactor(0.85)`).

**Listening highlight.** Sentence band = `theme.speak` at 40% under every line of the sentence (one rectangle per line,
4 pt radius, 3 pt padding); word = `theme.speak` at 100% on top. Static, no animation.

### New frames
| Page | Frame | Node ID |
|---|---|---|
| iPhone screens, section `R4 screens 31-37 (CONTRACT-R4)` `148:611` | 31 Reader: Peach, 21 pt relaxed, gray bar | `148:612` |
| | 32 Reader: comfort filter on, Cream white (relaxed, gentle focus, grain) | `148:676` |
| | 33 Reader: listening, sentence band and word, Cream white | `148:742` |
| | 34 Reader: word card with Look up, Oat (Say it again, Look up, Close; card sits above the bar, page text ends above it) | `148:815` |
| | 35 Reader: Where was I? card, Peach (last two sentences, Continue, Not now) | `148:881` |
| | 36 Lagom Plus (one-time unlock, free vs Plus lists, Restore, Family Sharing, no printed price) | `149:791` |
| | 37 Settings R4: size, spacing density, Peach, dimmer, highlight mode, speed, Comfort filter, rest reminder, Where was I?, eye-exam note, **Labs** (One word at a time, Bold word starts; "No study shows these help"; off while Comfort filter is on), 440 x 1745 | `149:845` |
| | 38 Library: add text (Paste text, Open a file, Fetch from link (online), Share sheet note) | `149:972` |
| iPad screens, section `R4 iPad and iPhone Duo screens` `150:74` | 41 iPad reader: Peach, gray bar, 1032 x 1376 | `150:75` |
| | 42 iPad reader: listening, sentence band and word | `150:149` |
| | 43 iPhone Duo unfolded: two-page spread, Peach, 872.6 x 1240.4 (2007 x 2853 at 2.3x); hairline fold, 48 pt gutters | `150:228` |
| | 44 iPhone Duo unfolded: comfort filter, gentle focus on the right page | `150:1328` |

Copy notes: no condition names anywhere (scripted text search; the only hits are the "Not a medical treatment" disclaimers).
"Bold word starts" is not called Bionic. Lagom Plus shows no price: the App Store sheet shows the local price.
Settings and Lagom Plus are full screens reached by navigation, not sheets.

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
| Store art (`35:70`) | 40 R4 store frames (R3 frames deleted), see "Store screenshots (R4, Lagom)" below | sections `151:1004`, `151:1405`, `151:1597`, `151:2129`, `151:2332`, `151:2535`, `151:2738`, `151:2941` |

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
| **Peach** (R4, mode 8) | F2DCC2 | 1C1B18 | 4A3F33 | EAD2B5 | E2C4A0 | E7C79A | 6B3A1C | F2DCC2 | 7C6E5E |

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

## Reader numbers (R3, 17 pt; superseded by the R4 section above for the default)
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

## Store screenshots (R4, Lagom)

Page **Store art** (`35:70`). The R3 store sections were deleted. Sections: `R4 Store 6.9in en` `151:1004`, `es` `151:2129`,
`fr` `151:2332`, `de` `151:2535`, `it` `151:2738`, `pt-BR` `151:2941` (6 frames each, 1320 x 2868), `R4 Store 13in en`
`151:1405` (2 frames, 2064 x 2752), `R4 Store Duo inner en` `151:1597` (2 frames, 2007 x 2853). Each frame = `Caption`
(Literata), `Screen` (a scaled clone of the R4 screen frame: 2.3x iPhone, 1.4x iPad, 1.645x Duo; 1 pt hairline outline),
`brand` ("Lagom", bottom left) and `store-url` (`{{STORE_URL}}`, bottom right, faint).

| NN-name (iPhone) | Source screen | en frame |
|---|---|---|
| 01-reading-page | 31 | `151:1005` |
| 02-comfort-filter | 32 | `151:1070` |
| 03-listening | 33 | `151:1137` |
| 04-hear-a-word | 34 | `151:1211` |
| 05-share-import | 38 | `151:1275` |
| 06-lagom-plus | 36 | `151:1330` |

iPad: `151:1406` 01-reading-page (41), `151:1499` 02-listening (42). Duo: `151:1598` 01-two-page-spread (43),
`151:1731` 02-comfort-filter (44). Captions and the swap procedure: `assets/store/README.md` (captions for 04 and 06 are
provisional until the aso agent adds them).

## What was exported where
| Path | What |
|---|---|
| `assets/store/<locale>/iphone/NN-name.png` | en es fr de it pt-BR, 6 each, 1320 x 2868 RGB |
| `assets/store/en/ipad/NN-name.png`, `assets/store/en/duo/NN-name.png` | 2 each, 2064 x 2752 and 2007 x 2853 RGB |
| `assets/figma/screens/31..38-*.png`, `43-duo-two-page-spread.png` | R4 screens at 1x (440 wide; 37 is 440 x 1745; 43 is 873 x 1241) |
| `assets/figma/screens/01..23-*.png` | R3 screens (17 pt, kept for reference; superseded where R4 differs) |
| Illustration imagesets, `assets/figma/illustrations/`, `assets/figma/svg-src/` | unchanged this round |

All exported PNGs: zero `#FFFFFF` and zero `#000000` pixels, opaque RGB.

## Known gaps
- Store UI text is the English mockup in every locale; replace with real-UI captures once the app builds.
- Captions 04 and 06 are figma7's provisional lines (the captions file still has 5 lines).
- The iPhone Duo size (2007 x 2853) is taken from the task, not from an Apple spec page; verify before upload.
- R4 screens not drawn: One word at a time running view, rest reminder line, dimmer in action, the share-extension "3 free
  items" prompt, Soft dark versions of the new screens.
- The comfort-mode hex values are still Figma's computation; confirm against `Theme.applying` output.
- The 6.5 in (1284 x 2778) store size is still not made.
