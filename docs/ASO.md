# App Store text and search (ASO)

Status 2026-12-05: brand **Lagom**, name pattern **B**, rendered for 27 UI locales. All limits pass. Every translation is
machine-written and needs native review before submission (see "Honest limits").

## What exists
| Path | What |
|---|---|
| `appstore/metadata/<locale>/` | The templates, 27 folders. Every place the app name appears holds the literal token `{{BRAND}}`. Files: `name_options.json`, `subtitle.txt`, `keywords.txt`, `promotional_text.txt`, `description.txt`, `release_notes.txt`, `screenshot_captions.txt`, `audience_terms.json` |
| `appstore/final/<locale>/` | Rendered text for the chosen brand and pattern (`name`, `subtitle`, `keywords`, `promotional_text`, `description`, `release_notes`, `screenshot_captions`, all `.txt`) plus `render_info.json` |
| `appstore/fastlane/metadata/<code>/` | fastlane `deliver` layout (28 App Store Connect locales), with the support, marketing and privacy addresses |
| `appstore/listing.csv` | One row per locale and field: `locale, field, value, length, limit, status` |
| `tools/aso/check_limits.py` | Validates the templates (budgeted for a 10 character brand) |
| `tools/aso/render.py` | `--brand "<Brand>" --pattern A|B|C`: fills the token, validates, writes `appstore/final` |
| `tools/aso/to_fastlane.py` | Maps our locales to App Store Connect codes, writes the fastlane folder and `listing.csv` |
| `tools/aso/itunes_probe.py` | Public iTunes Search API probe used for the competitor and name screens (about 20 calls a minute) |
| `tools/aso/data/*.json` | Raw screening results, fetched 2026-12-03 (competitors, name collisions, local search terms) |
| `tools/aso/tests/test_aso.py` | 30 unit tests, `python3 -m unittest discover -s tools/aso/tests` |

Commands, from the repository root:
```
python3 tools/aso/check_limits.py
python3 tools/aso/render.py --brand "Lagom" --pattern B
python3 tools/aso/to_fastlane.py
```
Exit code 1 means a limit or a house rule is broken (nothing is written for a locale that fails).
A failed `render.py` run still writes the locales that passed, so after any test with another brand or pattern, rerun with the real brand before `to_fastlane.py`.

## Limits enforced
Name 30, subtitle 30, keywords 100 (comma separated, no spaces around commas), promotional text 170, description 4000,
release notes 4000, screenshot captions 20 lines: a title (40) and a sentence (100) for each of the ten pictures. Also: no `{{BRAND}}`
left after rendering, NFC text, no emoji, no treatment or outcome wording, no third-party marks, no marketing words
("free", "best", "#1") in name, subtitle or keywords, the visual snow term only inside the keyword field, the closing line
equal to the in-app translation of "A reading-comfort app. Not a medical device." (read from `tools/l10n/work/<locale>.json`),
and no keyword word repeated from the name options or the subtitle (repeats add nothing to search and are reported).

## Name patterns
- **A** `Lagom`: weakest search, and the bare word "Lagom" is already an app name in several storefronts (see below). Not recommended.
- **B** `Lagom: Reading Aid` (localised descriptor, for example `Lagom: Lesehilfe`, `Lagom : Aide à la lecture`): chosen.
  Subtitle carries the audience (`For dyslexia & tired eyes`, localised). Descriptors are written so a brand of up to 10
  characters still fits 30 characters in every locale (the tightest are es, fr, fr-CA and it, exactly 10).
- **C** `Lagom: Dyslexia Reading Aid`: strongest for "dyslexia" searches, but the localised descriptor is long. It is kept
  only where it fits the 10 character budget (nl, fi, cs); elsewhere `name_options.json` has `"C": null` and a `C_reason`.
  Real brand "Lagom" has 5 characters, so a hand-written C would fit in more locales if the owner ever wants it.
  The renderer refuses pattern C wherever C is null (verified: `render.py --pattern C` exits 1 for 24 locales).

## Keyword strategy per language family
The field is 100 characters; words are matched individually and in combination across name, subtitle and keywords, so
multi-word phrases are split into single words and nothing is repeated. Singular and plural, and the brand, do not need to
be added. Each `audience_terms.json` records which local word was used, where it sits, and how sure we are.

- **English.** Name has "reading aid", subtitle has "dyslexia" and "tired eyes", so none of those words is repeated. Four lines since 1.2, because each country
  reads its own: `en-US` (US only), `en-GB` (UK and most other countries), `en-CA` (Canada, which reads only this and `fr-CA`) and `en-AU` (Australia and New
  Zealand, which also read `en-GB`; so this line holds only other words). They carry reader, font, ruler, overlay, timer, strain, classic, aloud, text, speech, pdf,
  epub, `dyslexic`, `adhd` and `visual snow` (search words only: a condition is never named as something the app helps with). `colour` is spelled the British way
  in `en-GB`. Reasons per word: `audience_terms.json`.
- **Romance (es, ca, fr, fr-CA, it, pt-BR, pt-PT, ro).** Phrase words are split: `voz,alta,texto,leer` (es), `synthèse vocale`
  kept as a phrase in fr and it where it is the set expression. Local dyslexia words: dislexia, dislèxia, dyslexie, dislessia,
  dislexie; person forms (disléxico, dyslexique, dislessici, dislexici) go in keywords because the subtitle holds the noun.
  Specific local terms: `DSA` (it, the Italian learning-difficulties acronym), `dys` (fr). Visual snow is translated where
  a usual local name exists (nieve visual, neige visuelle, neve visiva) and left as `visual snow` elsewhere.
- **Germanic (de, nl, sv, da, nb).** Compounds matter: Vorlesen, Hörbuch, Sprachausgabe, uppläsning, oplæsning, opplesing,
  voorlezen, luisterboek. German adds `LRS` (Lese-Rechtschreib-Schwäche) and the alternative spelling `Dyslexie`; Legasthenie
  is in the subtitle. Danish puts `ordblinde` in the subtitle with `dysleksi` and `ordblindhed` as keywords; Norwegian uses dysleksi in the subtitle with `ordblind` and `lesevansker` as keywords (ordblind is the everyday word).
- **Slavic (pl, cs, sk, hr).** Inflection means keywords use the form people type: dyslektyków, dyslektiky, dyslektikov,
  disleksičare. Reading-aloud terms: lektor (pl), předčítání (cs), predčítanie (sk), naglas (hr). Diacritics are kept (the
  store folds them in search, but the keyword text stays correct).
- **Uralic and Baltic (fi, hu, et, lv, lt).** fi: lukihäiriö, ääneen, äänikirja; hu: diszlexiás, olvasászavar, felolvasás;
  et, lv, lt have no store localisation of their own, so their folders are kept (UI language, future use) but are skipped
  by `to_fastlane.py`.
- **Turkic and Austronesian (tr, id, ms) and Vietnamese (vi).** tr: disleksi, sesli, seslendirme; id and ms: disleksia, teks,
  suara, pembaca, `kelelahan`/`kepenatan` for eye strain. vi uses the diacritics form `chứng khó đọc` in the subtitle and the
  loan word `dyslexia` in keywords, plus `giọng nói`, `văn bản`, `phông chữ`.
- **Visual snow.** The English phrase is the most common label even in non-English storefronts, so it is the default
  keyword; it is placed in the keyword field only, never in the description or subtitle.

## Competitors (US store, screened 2026-12-03 with the public iTunes Search API)
Ratings in brackets. Search-volume data is not available to us.

| Segment | Apps (ratings) | What it tells us |
|---|---|---|
| Dyslexia-specific readers and aids | Dyslexia & ADHD: dys reading (98), Dyslexia Reader (0), DyslexiaBuddy (11), Lexy: Dyslexia Reading Tutor (320), MYdys - aid for dyslexia (2), GoLexic (5), ReadGenie: Dyslexia Reading (29), ClearPage: Dyslexia Reader (1), Text reader dyslexia, Scandys (25), Lexico: A Dyslexia Reading Aid (12), Leksa - Dyslexia Helper (101), Easy Dyslexia Aid ($2.99, 25), Dyslexia Font: OpenDyslexic (445) | Thin: almost all under 500 ratings. A well-described, well-reviewed app can rank. "Reading aid" and "aid for dyslexia" already appear in names, so the pattern passes App Review |
| Tests and training | Dyslexia Quiz (498), Dyslexia Screening Test App (139), Dyslexia Reading Test (30), Dystherapy (1), Dyslexia - Cognitive Research (2), Speech Blubs (60,603) | Different intent (screening, therapy). We must not read like them: no test, treatment or outcome wording |
| General text to speech and read aloud | Speechify (530,271), NaturalReader (9,324), Voice Dream - Natural Reader (14,561), Voice Aloud Reader (18,862), Text to Speech! (33,533), ElevenReader (12,007) | Crowded and owned by a few apps; we compete on calm, motion-free pages and the listening features, not on the generic phrase |
| EPUB and e-book readers | Apple Books (179,566), Epub Reader (11,562), PocketBook Reader (10,417), eBoox (3,894) | Format words (epub, pdf, ebook) are used as keywords, not as positioning |
| Reading ruler and eye strain | Reading Ruler - Screen Guide (0), Athena Eye Control - Reader (12), Eye Care 20 20 20 (386), Relax Eyes-Pro (190) | Small apps; ruler and strain words are cheap to rank for |
| Visual snow | Visual Snow Simulator OV (2), Visual Snow Syndrome Solace (0) | No real competing reader; the phrase is a low-competition keyword |
| Name collisions for "Lagom" | LagomVPN (99), Lagom: Simplified Food Tracker (8), Lagom - AI Interior Design, Lagom: Swipe Photo Organizer, plus several apps named exactly "Lagom" with 0 ratings (us, ca, gb, au, no, fr, br, tr) | Bare `Lagom` is taken, which is why pattern A is not recommended. No result for "Lagom Reading Aid" or "Lagom Reader" in us, ca, gb, au (de returned no results). This is a store screen only, not a trademark search |

## How to extend
- **Change the brand or pattern:** edit nothing; run `render.py --brand "<Brand>" --pattern A|B|C`, then `to_fastlane.py`. If the
  brand is longer than 10 characters, `check_limits.py` is the first tool to fail; shorten the descriptors, not the brand.
- **Edit a text:** change the template in `appstore/metadata/<locale>/` (never the rendered file), keep `{{BRAND}}`, then run
  the three commands above. `check_limits.py --locale de,fr --strict` checks selected locales and treats warnings as errors.
- **Add a locale:** copy `en/`, translate all eight files (including `audience_terms.json`, which must explain every keyword),
  add the code to `LOCALES` in `tools/aso/aso_common.py` and to the code map in `tools/aso/to_fastlane.py`. The closing
  disclaimer line must match the app's own translation in `tools/l10n/work/<locale>.json`.
- **Add a keyword:** it must be a word absent from name options and subtitle, and explained in `audience_terms.json`.
- **Refresh the screens:** `python3 tools/aso/itunes_probe.py competitors --out tools/aso/data/competitors_<date>.json` and
  `names --terms "<Brand>" --countries us,ca,gb,au,de`. Keep calls under about 20 a minute.
- **When the feature set changes:** `description.txt` in `en` is the source; update it first, then the other 26. Every claim
  must match the build (lock-screen controls, Personal Voice, screenshot text recognition, EPUB and PDF import, syllable split).
- **Fields outside this tool:** support URL, marketing URL, privacy policy URL, category, age rating and App Privacy answers
  (the app collects nothing; the one optional article fetch happens only on tap) are set in App Store Connect.

## Honest limits
- **No search-volume or difficulty data.** Apple's public API returns results, not demand. Keyword choice is judgement based
  on the competitor screen above and on how people name the need. Real numbers need Apple Search Ads' keyword tool (free in an
  Apple Search Ads account) or a paid ASO tool. After release, watch Search Ads and App Store Connect analytics and rotate
  keywords; the name, subtitle and keywords can change with any app update.
- **Translations are machine-written** (26 of 27 locales; English is the source). Treat them as drafts. Each `audience_terms.json`
  carries a confidence note per term. A native reader must check grammar, tone, the local word for dyslexia and for
  visual snow, the French spacing before a colon, and that no sentence reads as a treatment or outcome claim.
- **Store localisations.** Estonian, Latvian and Lithuanian are not known App Store localisations, so those three are not
  uploaded; their text is kept for the in-app language only. Verify this in App Store Connect before relying on it. Spanish
  is uploaded to both es-ES and es-MX with the same text, and Norwegian Bokmål is uploaded as `no`.
- **Name screens are not legal clearance.** The iTunes Search API finds app-name collisions only. Check USPTO, EUIPO and
  CIPO trademarks and social handles before launch.
- **Wording policy.** The app is a general reading-comfort app, not a medical device. Visible text names dyslexia only as
  audience wording ("For dyslexia & tired eyes"), never as a treatment, symptom or outcome. `visual snow` appears only in the
  keyword field. App Review can still query a condition word in a subtitle. Fallback if that happens: a neutral subtitle such as
  `Calm, paged text reader` with the audience words moved into the keyword field.
- **Owner TODOs.** `support_url.txt` and `marketing_url.txt` are empty files; screenshots and their captions
  (`screenshot_captions.txt`) still have to be produced and uploaded.
