# Fonts

Owner: agent "fonts". Everything between `BEGIN GENERATED` / `END GENERATED` markers is rewritten by
`tools/fonts/build_fonts.py --update-doc docs/FONTS.md` and `tools/fonts/coverage.py --update-doc docs/FONTS.md`.
Edit around them, not inside.

## What is bundled

Six static TrueType files and three licence texts, all under the SIL Open Font License 1.1, in
`DyslexiaRead/Resources/Fonts/`:

- Atkinson Hyperlegible (Braille Institute of America and Applied Design Works), Regular and Bold. This is the
  upstream **Atkinson Hyperlegible Next v2.001** with only its name table changed (see "Atkinson Hyperlegible:
  Next v2.001 under the old PostScript names" below).
- Lexend (The Lexend Project Authors), Regular and Bold, byte for byte as published.
- Literata (The Literata Project Authors), Regular and Bold, byte for byte as published.

Nothing was instanced, subset, merged or hinted again. The PostScript names the app calls through
`UIFont(name:)` are unchanged from CONTRACT.md, so no Swift code changed.

## Files, names and checksums

<!-- BEGIN GENERATED fonts-table -->
| File | Style | PostScript name | usWeightClass | Bytes | sha256 |
|---|---|---|---|---|---|
| `AtkinsonHyperlegible-Regular.ttf` | Regular | `AtkinsonHyperlegible-Regular` | 400 | 65,924 | `a692f1d5028c0360bb6331157d8a000d93143f56a2d8d28624cab88f82bf9b4a` |
| `AtkinsonHyperlegible-Bold.ttf` | Bold | `AtkinsonHyperlegible-Bold` | 700 | 67,636 | `25f59ff917899768d217a221dfba8c5b3eb692dc979b9d6cb10902371c8d4601` |
| `Lexend-Regular.ttf` | Regular | `Lexend-Regular` | 400 | 100,264 | `e2082c28389e9871d5d77ae9163d5c0c1c259fe39bdac91f73d56a600b61f60f` |
| `Lexend-Bold.ttf` | Bold | `Lexend-Bold` | 700 | 105,564 | `4509838acc21f2c066e9874c9c5eb52b9b8cdac1771a9c1fe9e7e2cda41ce082` |
| `Literata-Regular.ttf` | Regular | `Literata-Regular` | 400 | 319,964 | `0390890de9bb9d5862a6ba4125b82c61792ccc3d66b63e73eee75c1a16fcd208` |
| `Literata-Bold.ttf` | Bold | `Literata-Bold` | 700 | 331,304 | `b6af95b3b443cdbce964aa06741596987f2f5c3ede46a2bc846e5addd99d061f` |
| **Total (6 TTF)** | | | | **990,656** (967.4 KiB) | |
<!-- END GENERATED fonts-table -->

Each file has name ID 6 (PostScript name) equal to its file stem on every platform record,
family name ID 1 equal to the family, name ID 2 equal to `Regular` or `Bold`, no name IDs 16/17,
`usWeightClass` 400/700, the matching `fsSelection` regular/bold bit, `head.macStyle`, `fsType` 0
(installable embedding) and no `fvar` table. The script checks all of this and exits non-zero
otherwise.

`ReaderFont` in DRCore must use exactly these PostScript names (they match CONTRACT.md):

| `ReaderFont.id` | `regular` | `bold` |
|---|---|---|
| `atkinson` | `AtkinsonHyperlegible-Regular` | `AtkinsonHyperlegible-Bold` |
| `lexend` | `Lexend-Regular` | `Lexend-Bold` |
| `literata` | `Literata-Regular` | `Literata-Bold` |
| `system` | `nil` | `nil` |

Version 1.2 added ten more. Six are bundled, four are already on iOS and cost nothing. Ids are permanent: never rename one.

| `ReaderFont.id` | Name shown | Group | Files | Hidden for |
|---|---|---|---|---|
| `inclusivesans` | Inclusive Sans | Plain | `InclusiveSans-Regular/Bold.ttf` | none |
| `luciole` | Luciole | Plain | `Luciole-Regular/Bold.ttf` | vi |
| `verdana` | Verdana | Wide and open | on iOS | checked on the device |
| `newyork` | New York | Bookish | on iOS (`.serif`) | checked on the device |
| `georgia` | Georgia | Bookish | on iOS | vi |
| `aleo` | Aleo | Bookish | `Aleo-Regular/Bold.ttf` | none |
| `opendyslexic` | OpenDyslexic | Heavy bottom | `OpenDyslexic-Regular.otf` | none |
| `rounded` | Rounded | Friendly | on iOS (`.rounded`) | checked on the device |
| `comicrelief` | Comic Relief | Friendly | `ComicRelief-Regular/Bold.ttf` | vi |
| `courierprime` | Courier Prime | Typewriter | `CourierPrime-Regular/Bold.ttf` | vi |

- `DyslexiaRead/Reader/ReaderFace.swift` is the one place that turns a font into a face. A font that is missing on a device, or that
  cannot draw the letters of the app's language (`LanguageLetters`), is left out of the list. The font in use always stays listed.
- The six bundled families are in the repository exactly as published. `ADDED` in `tools/fonts/build_fonts.py` holds their source and
  sha256. **Never subset, rename or change them:** OpenDyslexic has a Reserved Font Name.
- OpenDyslexic has no bold file here, on purpose: the published Bold puts the comma of ș and ț above the letter. Bold is drawn as the
  regular letter with a thicker stroke. Its own wide gaps are counted, so the space settings do not widen it twice.
- Luciole is CC BY 4.0, which asks for a visible credit; the other five are OFL 1.1. All credits and licence texts are in the app under
  Settings, Help and research, Font licenses.

## UIAppFonts for project.yml

`project.yml` already contains exactly this array, in this order. Nothing for the lead to change.

<!-- BEGIN GENERATED uiappfonts -->
```yaml
UIAppFonts:
  - AtkinsonHyperlegible-Regular.ttf
  - AtkinsonHyperlegible-Bold.ttf
  - Lexend-Regular.ttf
  - Lexend-Bold.ttf
  - Literata-Regular.ttf
  - Literata-Bold.ttf
  - InclusiveSans-Regular.ttf
  - InclusiveSans-Bold.ttf
  - Luciole-Regular.ttf
  - Luciole-Bold.ttf
  - Aleo-Regular.ttf
  - Aleo-Bold.ttf
  - OpenDyslexic-Regular.otf
  - ComicRelief-Regular.ttf
  - ComicRelief-Bold.ttf
  - CourierPrime-Regular.ttf
  - CourierPrime-Bold.ttf
```
<!-- END GENERATED uiappfonts -->

Bundling notes for the lead:

- xcodegen adds `DyslexiaRead/` as a group, so every non-`.md` file is copied flat into the app
  bundle root. That is why `UIAppFonts` lists bare filenames. If someone later turns
  `Resources/Fonts` into a folder reference, the entries must become `Fonts/<file>.ttf`.
- The licence texts (`OFL-*.txt`, `CC-BY-4.0-Luciole.txt`) are bundled too. That is intended: they ship inside the app and
  Settings shows them. Keep the folder to exactly the files the script knows, because anything else in it
  would also be bundled (the script fails if a stray file appears).
- iOS registers `UIAppFonts` fonts at launch. The first six are in use since 1.0. Whether `UIFont(name:size:)` returns each of the
  eleven files of 1.2 is **unverified until a device or simulator run**; a Linux box cannot test it. What was verified here:
  fontTools opens all of them, their PostScript names match, and fontconfig (`fc-scan`) reads the renamed Atkinson files as family
  "Atkinson Hyperlegible", PostScript name `AtkinsonHyperlegible-Regular` / `-Bold`.

## Sources and versions

<!-- BEGIN GENERATED sources -->
| Family | Version (name ID 5) | Upstream repo at pinned commit | Licence file | Licence sha256 | Changes |
|---|---|---|---|---|---|
| Atkinson Hyperlegible | Version 2.001; ttfautohint (v1.8.4.7-5d5b) | [googlefonts/atkinson-hyperlegible-next](https://github.com/googlefonts/atkinson-hyperlegible-next/tree/7925f50f649b3813257faf2f4c0b381011f434f1) `7925f50f64` (master HEAD (2025-02-21, 'Fix Cairo in CI'); TTFs last built in 5d633f80fc (2024-11-20)) | `OFL-AtkinsonHyperlegible.txt` | `aca6a428580965d2297d1b718042dd427c2a9443ece3b0d02d758e161e0c4030` | name table only: renamed from "Atkinson Hyperlegible Next" (IDs 1, 3, 4, 6), ID 10 added |
| Lexend | Version 1.008; ttfautohint (v1.8.4.7-5d5b) | [googlefonts/lexend](https://github.com/googlefonts/lexend/tree/7894f02b2e7eabc48595f1d4eff3b17b48c6e651) `7894f02b2e` (master HEAD (2023-03-02); TTFs last changed in cd26b9c253 (2022-09-22)) | `OFL-Lexend.txt` | `5da8505887d0fa7fe963445fd58852707fda34adfeb65af25c99d152bab285bd` | none, byte for byte upstream |
| Literata | Version 3.103; ttfautohint (v1.8.4.7-5d5b);gftools[0.9.29] | [googlefonts/literata](https://github.com/googlefonts/literata/tree/0c2761b727a1b3a7cffd313c37f0f5163dfc7a63) `0c2761b727` (release tag 3.103 (2023-05-19, 'Built fonts 3.103')) | `OFL-Literata.txt` | `8742963604cd89dc81437811a850018fc03b2bfad686d7422c8235967c87614e` | none, byte for byte upstream |

Download URLs (all pinned to a full commit sha):

- `AtkinsonHyperlegibleNext-Regular.ttf`: https://raw.githubusercontent.com/googlefonts/atkinson-hyperlegible-next/7925f50f649b3813257faf2f4c0b381011f434f1/fonts/ttf/AtkinsonHyperlegibleNext-Regular.ttf (installed as `AtkinsonHyperlegible-Regular.ttf`; upstream sha256 `88ed5c31a71584c7772963b02d04bef1eb7e3d2e9c8b9cb204339b1f82cf432c`)
- `AtkinsonHyperlegibleNext-Bold.ttf`: https://raw.githubusercontent.com/googlefonts/atkinson-hyperlegible-next/7925f50f649b3813257faf2f4c0b381011f434f1/fonts/ttf/AtkinsonHyperlegibleNext-Bold.ttf (installed as `AtkinsonHyperlegible-Bold.ttf`; upstream sha256 `994414047df66bb4998d01c1cb1eeb4a2ddc4622d1aa56bbb8adbeca7645b041`)
- `OFL-AtkinsonHyperlegible.txt`: https://raw.githubusercontent.com/googlefonts/atkinson-hyperlegible-next/7925f50f649b3813257faf2f4c0b381011f434f1/OFL.txt
- `Lexend-Regular.ttf`: https://raw.githubusercontent.com/googlefonts/lexend/7894f02b2e7eabc48595f1d4eff3b17b48c6e651/fonts/lexend/ttf/Lexend-Regular.ttf
- `Lexend-Bold.ttf`: https://raw.githubusercontent.com/googlefonts/lexend/7894f02b2e7eabc48595f1d4eff3b17b48c6e651/fonts/lexend/ttf/Lexend-Bold.ttf
- `OFL-Lexend.txt`: https://raw.githubusercontent.com/googlefonts/lexend/7894f02b2e7eabc48595f1d4eff3b17b48c6e651/OFL.txt
- `Literata-Regular.ttf`: https://raw.githubusercontent.com/googlefonts/literata/0c2761b727a1b3a7cffd313c37f0f5163dfc7a63/fonts/ttf/Literata-Regular.ttf
- `Literata-Bold.ttf`: https://raw.githubusercontent.com/googlefonts/literata/0c2761b727a1b3a7cffd313c37f0f5163dfc7a63/fonts/ttf/Literata-Bold.ttf
- `OFL-Literata.txt`: https://raw.githubusercontent.com/googlefonts/literata/0c2761b727a1b3a7cffd313c37f0f5163dfc7a63/OFL.txt
<!-- END GENERATED sources -->

### Atkinson Hyperlegible: Next v2.001 under the old PostScript names

The bundle used the original v1.006 (2021) until 2026-12-03. It was replaced because the original has no glyph for
two ordinary letters of two UI locales: Turkish dotted capital **İ** (U+0130) and Slovak **Ĺ ĺ** (U+0139, U+013A)
(it also lacks German ẞ and Dutch ĳ, which are optional). This was a defect in the app's own shipped text, not only
a theoretical gap: scanning `Content/**` against the cached v1.006 files reports U+0130 İ missing in
`Content_tr.swift`; against the bundled Next files the scan is clean.
`docs/font-coverage.json` shows Next has both. Next also keeps every code point the original had except U+00AD,
U+00B5 and U+2074 (and the control U+000D), so for the 27 locales it is better, not just different (the table "Atkinson
before and after" below is generated from both files).

What the swap does and does not change:

- **Modification.** Only the `name` table differs from upstream: IDs 1 (family), 3 (unique ID), 4 (full name) and 6
  (PostScript name) drop the word "Next", and ID 10 (description) says so. `tools/fonts/build_fonts.py` performs
  this and proves that every other table is byte-identical to upstream, and that `head` differs only in
  `checksumAdjustment`. The output is deterministic (same sha256 on two runs); the pin was made with
  fontTools 4.61.1, and a different fontTools that serialises the name table differently fails the build with a
  message instead of installing an unreviewed file.
- **Licence.** Upstream `OFL.txt` has the copyright line "Copyright 2020-2024 The Atkinson Hyperlegible Next Project
  Authors" and declares **no Reserved Font Name** (the only "Reserved Font Name" text is the licence's own definition),
  so a renamed, otherwise unchanged copy is permitted. The licence file shipped is upstream's, unaltered. The
  previous v1.006 `OFL.txt` differed from it only in the copyright line and the URL.
- **Lost glyphs.** Next has no U+00AD (soft hyphen), U+00B5 (micro sign) or U+2074. Nothing in `Packages/` or
  `DyslexiaRead/` contains U+00AD or U+00B5 (grepped). Imported text could contain U+00AD (PDF and Word
  exports); whether CoreText then draws nothing or substitutes an invisible system glyph is **unverified**.
  The robust fix is for `TextModel.blocks` (core agent) to strip U+00AD, which also keeps it out of speech.
  The build now exempts these two code points from the Latin-1 requirement on purpose and reports them as
  informational gaps.
- **Vertical metrics.** Next has larger ascent and descent, so at the same `lineHeight` multiple Atkinson lines
  are about 5% taller than before (natural line height 1.240 em before, 1.300 em now); x-height and cap height are
  unchanged and the average lower-case advance changes by under 1% (table "Font metrics" below). Column width is measured from the real font, so
  `ReaderTypesetter` needs no change; the reader agent should only know that Atkinson pages hold slightly fewer lines.
- **Naming in the UI.** The in-app font name can stay "Atkinson Hyperlegible". An "About / licences" screen should
  credit "Atkinson Hyperlegible Next".
- **Undo.** `PREVIOUS_ATKINSON_*` in `build_fonts.py` keeps the v1.006 pins. Restoring the old `FAMILIES` entry from
  git history and rerunning the script reinstalls v1.006.

### Other decisions behind the picks

- **Literata: static `Literata-Regular/Bold.ttf`, which are the 12 pt optical size.** Upstream also
  ships a variable font with an `opsz` axis (7 to 72, default 12). One-off check, not part of the
  build script: instancing the upstream variable font at `wght` 400, `opsz` 12 reproduces the static
  Regular's advance width for all 1789 glyphs, so the static files are the text optical size. The
  brief's "fix opsz to about 14" only applied to a variable source, so the variable font is not used.
  Bold matched 1713 of 1789 advance widths at `opsz` 12, so the Bold static is the same design
  with small per-glyph differences, not exactly the instance.
- **Lexend: static `fonts/lexend/ttf` files.** Upstream's variable file also has a `HEXP`
  (expansion) axis; the static Regular/Bold are the plain weights the calibration needs.
- All six are TrueType (`glyf`) files with hinting, which iOS accepts without conversion.
- **Newer upstream builds.** The pinned Lexend and Literata commits are the latest font builds in their repositories,
  and by their commit messages the three most recent commits to `ofl/lexend` and `ofl/literata` in `google/fonts` (checked
  2026-12-03) touch only metadata, upstream info or documentation images, so no fuller build exists for them; both already
  cover all 27 locales. Atkinson Hyperlegible Next is the
  only upstream with fuller coverage than the bundle had. It still has no Vietnamese tonal letters, and no other
  upstream release of the family adds them.

## Coverage

Required for every font (script fails if any is missing): basic Latin U+0020-007E, Latin-1 supplement
U+00A0-00FF except U+00AD and U+00B5 (see above), curly quotes U+2018/2019/201C/201D, en and em dash, ellipsis.
All six pass.

<!-- BEGIN GENERATED coverage -->
| Font | Glyphs | cmap entries | Required sets | Gaps that fall back to a system font |
|---|---|---|---|---|
| `AtkinsonHyperlegible-Regular` | 392 | 362 | all present | soft hyphen U+00AD, micro sign U+00B5: 2 of 2; Unicode hyphen/figure dash/bar U+2010-2012, U+2015: 4 of 4; thin/hair/en/em space U+2009 U+200A U+2002 U+2003: 3 of 4; primes and arrow U+2032 U+2033 U+2192: 3 of 3; Latin Extended-A U+0100-017F: 35 of 128 |
| `AtkinsonHyperlegible-Bold` | 392 | 362 | all present | soft hyphen U+00AD, micro sign U+00B5: 2 of 2; Unicode hyphen/figure dash/bar U+2010-2012, U+2015: 4 of 4; thin/hair/en/em space U+2009 U+200A U+2002 U+2003: 3 of 4; primes and arrow U+2032 U+2033 U+2192: 3 of 3; Latin Extended-A U+0100-017F: 35 of 128 |
| `Lexend-Regular` | 850 | 685 | all present | Unicode hyphen/figure dash/bar U+2010-2012, U+2015: 1 of 4; thin/hair/en/em space U+2009 U+200A U+2002 U+2003: 2 of 4; primes and arrow U+2032 U+2033 U+2192: 2 of 3; Latin Extended-A U+0100-017F: 1 of 128 |
| `Lexend-Bold` | 850 | 685 | all present | Unicode hyphen/figure dash/bar U+2010-2012, U+2015: 1 of 4; thin/hair/en/em space U+2009 U+200A U+2002 U+2003: 2 of 4; primes and arrow U+2032 U+2033 U+2192: 2 of 3; Latin Extended-A U+0100-017F: 1 of 128 |
| `Literata-Regular` | 1789 | 1163 | all present | Unicode hyphen/figure dash/bar U+2010-2012, U+2015: 1 of 4; thin/hair/en/em space U+2009 U+200A U+2002 U+2003: 2 of 4; Latin Extended-A U+0100-017F: 1 of 128 |
| `Literata-Bold` | 1789 | 1163 | all present | Unicode hyphen/figure dash/bar U+2010-2012, U+2015: 1 of 4; thin/hair/en/em space U+2009 U+200A U+2002 U+2003: 2 of 4; Latin Extended-A U+0100-017F: 1 of 128 |
<!-- END GENERATED coverage -->

What the gaps mean in practice:

- When a character has no glyph in the chosen font, CoreText draws it from a system font. Nothing
  crashes, but that glyph has different shape and width, so line breaking measured with the reader's
  `ReaderTypesetter` can be off by a fraction of a character for those few characters.
- Atkinson lacks U+2010 (Unicode hyphen), U+2011 (non-breaking hyphen), U+2012, U+2015, the hair, en and em spaces
  and U+2192 (it has the thin space U+2009). Word processors sometimes paste U+2010/U+2011. The `core` agent could map
  U+2010-2012 to `-` in `TextModel.blocks` so imported text keeps one hyphen shape. This is a suggestion for the lead,
  not something this agent owns.
- Of the 128 Latin Extended-A letters Atkinson now lacks 35: the tilde letters Ĩ ĩ Ũ ũ (part of the Vietnamese gap), breve
  letters (Ĕ Ĭ Ŏ Ŭ), macron Ō, the Esperanto circumflex letters (Ĉ Ĝ Ĥ Ĵ Ŝ), Ŋ, Ŧ, Ŗ, ĸ, ŉ, ſ and Ŀ ŀ. Apart from
  Vietnamese none is an ordinary letter of the 27 locales; the optional ones (Ō ŗ, Ŀ ŀ) are in the tables below.
- U+00A0 (no-break space) is in all six fonts.
- Non-Latin text: Literata has Cyrillic and Greek; Atkinson and Lexend have none, so Cyrillic, Greek, Arabic, CJK and
  symbols such as U+2713 or U+2192 always come from the system font. Currency signs: U+20AC is in all three,
  U+20BA (lira) and U+20AB (dong) are not in Atkinson. The app is currency neutral, so this is informational.

## Locale coverage

`tools/fonts/coverage.py` answers: for each UI locale (`en es fr fr-CA de it pt-BR pt-PT nl sv da nb fi pl cs sk hu ro
hr ca tr id ms vi et lv lt`), which characters does the language need, and which of the six files lack them?
Output: `docs/font-coverage.json` (locale to PostScript name to missing characters, plus status and the full
required sets) and the tables below. Regular and Bold have identical gaps in every locale.

How the required sets are built (all of it in the script, reviewable, with a self-test that guards the look-alikes
Romanian comma-below versus cedilla, Turkish dotted versus dotless i, and Hungarian double acute versus umlaut):

| Tier | Contents | Missing means |
|---|---|---|
| letters | the alphabet in upper and lower case (CLDR "main" exemplar letters), ASCII, in-word punctuation (Catalan l·l middle dot U+00B7) | **hide** the font for that locale |
| optional | legacy, discouraged or loan-word letters: Romanian cedilla ş ţ, German ẞ, Dutch ĳ, Catalan ŀ, Latvian ō ŗ, Croatian digraph code points ǆ ǉ ǌ, Portuguese-BR ü, Turkish â î û | still fine, the rare character falls back |
| punct | no-break space, curly and low-9 quotes („ ‚ “ ” ‘ ’), guillemets and single guillemets, en and em dash, ellipsis, ¿ ¡, U+202F | **fallback** is acceptable |
| numbers | symbols `Text(value, format:)` emits for the locale: U+202F (fr), U+2212 (sv nb fi hr et lt) | fallback is acceptable |
| combining | Vietnamese tone marks U+0300 0301 0303 0309 0323, for text pasted in decomposed form | ok |

Romanian required letters are **ș ț** (U+0219, U+021B, comma below). Vietnamese is the full tonal set: 12 vowels in 6 forms
as precomposed code points, including Ơ ơ Ư ư (Latin Extended-B) and U+1EA0-U+1EF9, plus Đ đ. Turkish has both İ and ı.
Hungarian has ő and ű (double acute).

Two independent cross-checks (both rerunnable, `--cldr-check` and `--fc-check`):

- **CLDR 49.0.0** (`unicode-org/cldr-json` tag, exemplar characters, quotation delimiters and number symbols): every CLDR
  "main" letter, every quotation mark and every non-ASCII number symbol of all 27 locales is in the script's sets,
  and every letter in the script's tables is in CLDR main or auxiliary. Result: 27 of 27 OK.
- **fontconfig `fc-scan`** (its own orthography tables): agrees with the script's hide verdicts for the bundled files and for
  the previous Atkinson (it also lists sk, tr, vi as uncovered for v1.006). It is stricter only for Catalan (ŀ Ŀ) and
  Latvian (Ō ō Ŗ ŗ), which the script classes as optional on purpose (Catalan l·l is typed with U+00B7; the Latvian
  letters are pre-1946 spelling).

### Result per locale and font (generated)

<!-- BEGIN GENERATED locale-matrix -->
| Locale | Atkinson Hyperlegible | Lexend | Literata |
|---|---|---|---|
| `en` English | full | full | full |
| `es` Spanish | full | full | full |
| `fr` French | fallback: U+202F | fallback: U+202F | fallback: U+202F |
| `fr-CA` French (Canada) | full | full | full |
| `de` German | full | full | full |
| `it` Italian | full | full | full |
| `pt-BR` Portuguese (Brazil) | full | full | full |
| `pt-PT` Portuguese (Portugal) | full | full | full |
| `nl` Dutch | full | full | full |
| `sv` Swedish | full | full | full |
| `da` Danish | full | full | full |
| `nb` Norwegian Bokmal | full | full | full |
| `fi` Finnish | full | full | full |
| `pl` Polish | full | full | full |
| `cs` Czech | full | full | full |
| `sk` Slovak | full | full | full |
| `hu` Hungarian | full | full | full |
| `ro` Romanian | full | full | full |
| `hr` Croatian | ok (optional: Ǆ ǅ ǆ Ǉ ǈ ǉ Ǌ ǋ ǌ) | full | full |
| `ca` Catalan | ok (optional: Ŀ ŀ) | full | full |
| `tr` Turkish | full | full | full |
| `id` Indonesian | full | full | full |
| `ms` Malay | full | full | full |
| `vi` Vietnamese | **hide**: 96 letters, e.g. Ĩ ĩ Ũ ũ Ơ ơ Ư ư | full | full |
| `et` Estonian | full | full | full |
| `lv` Latvian | ok (optional: Ō ō Ŗ ŗ) | full | full |
| `lt` Lithuanian | full | full | full |
<!-- END GENERATED locale-matrix -->

Legend: **full** nothing missing; **ok** only optional letters missing; **fallback** only punctuation or number symbols
missing, drawn per character from a system font; **hide** a required letter is missing. The cell for Vietnamese lists
the count because 96 letters is too long to print.

### Gaps in detail (generated)

<!-- BEGIN GENERATED locale-gaps -->
- **Atkinson Hyperlegible**
  - `fr`: punct U+202F (NARROW NO-BREAK SPACE); numbers U+202F (NARROW NO-BREAK SPACE)
  - `hr`: optional U+01C4 Ǆ, U+01C5 ǅ, U+01C6 ǆ, U+01C7 Ǉ, U+01C8 ǈ, U+01C9 ǉ, U+01CA Ǌ, U+01CB ǋ, U+01CC ǌ
  - `ca`: optional U+013F Ŀ, U+0140 ŀ
  - `vi`: combining U+0309 (COMBINING HOOK ABOVE), U+0323 (COMBINING DOT BELOW); letters: 96 missing (U+0128 Ĩ, U+0129 ĩ, U+0168 Ũ, U+0169 ũ, U+01A0 Ơ, U+01A1 ơ, ...)
  - `lv`: optional U+014C Ō, U+014D ō, U+0156 Ŗ, U+0157 ŗ
- **Lexend**
  - `fr`: punct U+202F (NARROW NO-BREAK SPACE); numbers U+202F (NARROW NO-BREAK SPACE)
- **Literata**
  - `fr`: punct U+202F (NARROW NO-BREAK SPACE); numbers U+202F (NARROW NO-BREAK SPACE)
<!-- END GENERATED locale-gaps -->

### Atkinson before and after (generated)

Locales where the previous v1.006 files had any gap; every other locale was full. After the swap the remaining Atkinson
gaps are the ones in the matrix above.

<!-- BEGIN GENERATED previous-atkinson -->
| Locale | Atkinson v1.006 (previous bundle) |
|---|---|
| `fr` French | fallback: U+202F |
| `de` German | ok (optional: ẞ) |
| `nl` Dutch | ok (optional: Ĳ ĳ) |
| `sk` Slovak | **hide**: Ĺ ĺ |
| `hr` Croatian | ok (optional: Ǆ ǅ ǆ Ǉ ǈ ǉ Ǌ ǋ ǌ) |
| `ca` Catalan | ok (optional: Ŀ ŀ) |
| `tr` Turkish | **hide**: İ |
| `vi` Vietnamese | **hide**: 98 letters, e.g. Ĩ ĩ Ũ ũ Ơ ơ Ư ư |
| `lv` Latvian | ok (optional: Ō ō Ŗ ŗ) |
<!-- END GENERATED previous-atkinson -->

### Font metrics (generated)

<!-- BEGIN GENERATED font-metrics -->
| Font | Version | Ascent | Descent | Natural line height | x-height | Cap height | Avg lower-case advance |
|---|---|---|---|---|---|---|---|
| `AtkinsonHyperlegible-Regular` | 2.001 | 0.984 | 0.316 | 1.300 | 0.496 | 0.668 | 0.4867 |
| `AtkinsonHyperlegible-Bold` | 2.001 | 0.984 | 0.316 | 1.300 | 0.496 | 0.668 | 0.5256 |
| `Lexend-Regular` | 1.008 | 1.000 | 0.250 | 1.250 | 0.525 | 0.700 | 0.5492 |
| `Lexend-Bold` | 1.008 | 1.000 | 0.250 | 1.250 | 0.531 | 0.700 | 0.5817 |
| `Literata-Regular` | 3.103 | 1.177 | 0.308 | 1.485 | 0.507 | 0.700 | 0.5557 |
| `Literata-Bold` | 3.103 | 1.177 | 0.308 | 1.485 | 0.512 | 0.700 | 0.5962 |
| `AtkinsonHyperlegible-Regular (previous bundle)` | 1.006 | 0.950 | 0.290 | 1.240 | 0.496 | 0.668 | 0.4835 |
| `AtkinsonHyperlegible-Bold (previous bundle)` | 1.006 | 0.950 | 0.290 | 1.240 | 0.496 | 0.668 | 0.5277 |

All values in em (units per em 1000 for all six files).
<!-- END GENERATED font-metrics -->

### Recommendation

1. **Lexend and Literata cover all 27 locales completely** (Vietnamese included). Nothing to hide for any UI language.
2. **Atkinson Hyperlegible covers 26 of 27.** The one hide is **Vietnamese**: 96 of its 134 non-ASCII letters have no glyph, so
   nearly every Vietnamese word would be drawn half in Atkinson and half in a system font. In `vi`:
   - do not offer Atkinson as a reading font, and do not include it in the "Find my fastest font" run (a fallback glyph
     in one candidate would skew the timing the calibration compares);
   - if `settings.fontId == "atkinson"` while the language is `vi`, show Lexend (or the system font) instead;
   - **chrome too:** CONTRACT-R2 sets all labels and buttons in Atkinson. When the app shows Vietnamese strings that gives
     the same mixed-font result, so `ChromeFont.label` should use the system font then. Key the chrome rule on the
     language the UI is actually shown in, `Bundle.main.preferredLocalizations.first == "vi"` (a device set to Vietnamese
     whose app has no `vi` strings shows English, where Atkinson is fine), and key the reader-font choice on the
     document language or the device language. Literata (titles) covers every locale, so titles need no exception.
   A ready-to-paste form for the core and shell agents (neither file is owned by this agent):
   ```swift
   // from docs/font-coverage.json "hide": families with no glyph for a required letter, per language
   static let unsupported: [String: Set<String>] = ["atkinson": ["vi"]]
   // ReaderFont: func supports(language: String) -> Bool { !(Self.unsupported[id]?.contains(language) ?? false) }
   ```
3. **Per-glyph system fallback is acceptable for everything else**, because it only ever replaces punctuation, a space, or a
   letter that is legacy or loan-word only:
   - `fr`: U+202F (narrow no-break space, the French number group separator and the space before ; : ! ? ») has no glyph in
     any of the six files, so French numbers such as "1 234" and spaced punctuation use a system space. A suggestion for
     the core agent: map U+202F to U+00A0 in `TextModel.blocks` so reading text spaces with the bundled font.
   - `hr` ǆ ǉ ǌ, `ca` ŀ, `lv` ō ŗ in Atkinson: optional letters, practically never typed.
4. **The language of the text matters more than the UI locale.** A user with an English UI can paste Turkish or Vietnamese
   text. The hide rule above is a UI-locale rule (what the app itself shows, and the sample and calibration language);
   for pasted text the per-glyph fallback applies and nothing crashes. If the reader agent wants to be stricter it can
   check the document's characters against `docs/font-coverage.json` `locales.<code>.required.letters`.
5. **Only if** the owner wants Atkinson on Vietnamese: this needs a font that has the glyphs, in the same style. No upstream release
   of Atkinson Hyperlegible has them, and drawing them ourselves is the "custom font" work this file already rules out.

### The app's own text (generated)

Beyond the Content scan above, this checks the app sources and the String Catalog:

<!-- BEGIN GENERATED content-locale -->
Scanned 12 Swift file(s) under `Packages/DRCore/Sources/DRCore/Content/`: 119 distinct string-literal characters, non-ASCII: ¿ À Ä Ç É Ö Ü ß à á â ã ä å ç è é ê ì í î ñ ò ó ô õ ö ù ú ü ą ć ę ğ İ ı ł ń Ś ś Ş ş ź ż ’ “ ” „.

Characters with no glyph in a bundled font: none, every character is covered by all six files.

App sources (`DyslexiaRead/**/*.swift`, 38 files): non-ASCII string characters · ‘ ’ “ ” −; uncovered by any bundled font: none.

String catalog `DyslexiaRead/Resources/Localizable.xcstrings` did not exist when this was generated, so the translated UI strings are not checked yet. Rerun with it present: `coverage.py` checks every locale's strings against all six files.
<!-- END GENERATED content-locale -->

## Coverage of the app's own text (Content files)

Checked against every string literal in `Packages/DRCore/Sources/DRCore/Content/**/*.swift` (comments
skipped, `\u{...}` escapes decoded, interpolations ignored):

<!-- BEGIN GENERATED content -->
Scanned 13 Swift file(s) (CalibrationPassages.swift, CompareTexts.swift, Content_de.swift, Content_es.swift, Content_fr.swift, Content_it.swift, Content_nl.swift, Content_pl.swift, Content_pt.swift, Content_sv.swift, Content_tr.swift, LocalizedContent.swift, Samples.swift): 113,428 string-literal characters, 119 distinct, 48 outside printable ASCII (¿ À Ä Ç É Ö Ü ß à á â ã ä å ç è é ê ì í î ñ ò ó ô õ ö ù ú ü ą ć ę ğ İ ı ł ń Ś ś Ş ş ź ż ’ “ ” „).
- `AtkinsonHyperlegible-Regular`: covers every character
- `AtkinsonHyperlegible-Bold`: covers every character
- `Lexend-Regular`: covers every character
- `Lexend-Bold`: covers every character
- `Literata-Regular`: covers every character
- `Literata-Bold`: covers every character
<!-- END GENERATED content -->

Re-run `python3 -I tools/fonts/build_fonts.py` after any change to the Content files. Exit code 2
means the fonts are intact but some text uses a character that a bundled font cannot draw.
All 12 Content files were filled when this was last generated (2026-12-03), and the scan found no character without a
glyph. `Localizable.xcstrings` did not exist yet, so the translated UI strings are **not** checked; rerun
`python3 -I tools/fonts/coverage.py --write --update-doc docs/FONTS.md` once it exists (it then checks every locale's strings
against all six files, and any gap is reported per locale and font).

## Rebuilding

```
python3 -I tools/fonts/build_fonts.py                       # download (if needed), install, verify
python3 -I tools/fonts/build_fonts.py --verify-only         # check what is installed, no network
python3 -I tools/fonts/build_fonts.py --update-doc docs/FONTS.md

python3 -I tools/fonts/coverage.py                          # locale coverage report on stdout
python3 -I tools/fonts/coverage.py --write --with-previous --update-doc docs/FONTS.md
python3 -I tools/fonts/coverage.py --check                  # exit 1 if docs/font-coverage.json is stale
python3 -I tools/fonts/coverage.py --cldr-check             # compare the tables with CLDR (network, cached)
python3 -I tools/fonts/coverage.py --fc-check               # compare with fontconfig's fc-scan
```

- Uses only the standard library and fontTools (any 4.x). `-I` keeps Python from importing code out of the
  download cache; `coverage.py` adds only its own folder to the import path.
- Downloads go to `/mnt/storage/Downloads/dyslexia-read-fonts` (override with `--cache`), are
  checked against the pinned sha256 values in the script, and a mismatch discards the partial
  download and stops the build. Files already in the cache with the right hash are reused with no network access.
- Address ordering: the script tries IPv4 first. On this dev box IPv6 to GitHub is black-holed
  and a plain `urllib` call otherwise stalls for minutes while `curl` works.
- To move to a newer upstream release: change the commit and the hashes in `FAMILIES`, rerun, and review the diff of
  this document. For Atkinson also keep the `upstream`/`upstream_sha256` fields and refresh the pinned output hashes
  only after the table-identity check has passed.

## Licence summary (not legal advice)

All three fonts are licensed under the SIL Open Font License 1.1. The full texts, copied verbatim
from upstream at the pinned commits, are `OFL-AtkinsonHyperlegible.txt`, `OFL-Lexend.txt` and
`OFL-Literata.txt` in `DyslexiaRead/Resources/Fonts/`. What that means for this app:

- Bundling and embedding the fonts in an app, including a paid or closed-source one, is permitted.
  The fonts may not be sold on their own.
- The copyright notice and the licence text must travel with the fonts. They do: the OFL files
  ship in the app bundle next to the fonts. Showing the three notices on an in-app "About / licences"
  screen would be a good additional step (that screen belongs to another agent).
- Copyright lines: Atkinson, "Copyright 2020-2024 The Atkinson Hyperlegible Next Project Authors"; Lexend, "Copyright
  2018 The Lexend Project Authors" in `OFL.txt` (the font's own name table says 2019; upstream
  inconsistency, left as published); Literata, "Copyright 2017 The Literata Project Authors".
- **Reserved Font Names.** Only Lexend declares one, "RevReading Lexend", in its `OFL.txt` copyright
  line. Atkinson Hyperlegible Next and Literata declare none. Lexend and Literata are shipped byte for byte. Atkinson is
  a modified version (name table only); with no Reserved Font Name declared, clause 3 does not restrict reusing the name, and
  the file stays under the OFL with upstream's copyright line intact. If anyone later subsets, converts or renames a Lexend
  file, re-read clause 3 of the licence first.
- Naming a font in the UI ("Atkinson Hyperlegible") to say which typeface is used is fine. Do not
  suggest the Braille Institute or the other authors endorse the app.

## Custom font decision

The owner allowed creating our own font. We are **not** designing a reading font, for these reasons:

1. Studies found no reliable benefit of "dyslexia fonts" once spacing is matched (Marinus 2016; Azzarello 2026). Those citations
   come from the owner's brief and were not independently re-checked by this agent. Since 1.2 the app offers OpenDyslexic all the
   same, **as a matter of taste, not as a fix**: some people simply like it. The app says so next to it. Never write "dyslexia font",
   "proven" or "helps dyslexia" in the app or the store text.
2. The same file reports that individual adults read up to 35% faster in their own fastest standard
   font and that preference does not predict speed (Wallace 2022, N=352; also from the brief). The
   useful lever is therefore per-user choice among good standard fonts, and the calibration screen
   ("Find my fastest font") already measures that on the user's own device.
3. A new face would be one more unvalidated calibration candidate with no evidence base. Even the
   included Lexend and Atkinson have no independent peer-reviewed reading-speed trials, per RESEARCH.md;
   they are candidates, not proven.
4. Drawing a text face with Latin coverage, kerning, hinting and bold is a large job whose outcome
   could not be tested on readers here. Spacing, which the evidence supports, is handled by
   `ReaderSettings` (letter spacing, word spacing, line height), not by glyph design.

Adding a font: an entry in `ReaderFont.all` (new id, never reused), the files and licence in `Resources/Fonts`, a line in
`UIAppFonts` in `project.yml`, an entry in `ADDED`, a credit on the licenses page, and its one-line description in 27 languages.

## Adobe Fonts

Adobe Fonts cannot be embedded in an iOS app. Adobe's help pages say the licence does not allow
embedding fonts in mobile or desktop applications, which needs a licence bought from the foundry
([Adobe: licensing notes](https://helpx.adobe.com/fonts/using/purchase-license-fonts.html),
[web font licensing](https://helpx.adobe.com/mena_en/fonts/using/webfont-licensing.html)). This
was read through a search summary because Adobe's pages returned HTTP 403 to a direct fetch, so
re-check the current terms before relying on it. Adobe Fonts are therefore for **marketing assets
only** (App Store screenshots, the website, Figma/Express layouts), never for the app bundle. Anything
rendered in the app uses the three OFL families above or the system font.
