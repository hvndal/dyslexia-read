# Naming and App Store search (discussion record, 2026-12-03)

Status: **name not chosen.** The owner wants to discuss it first. Do not rename anything until a name is picked.
Until then every store text uses the token `{{BRAND}}` and the code keeps the working title.

## How the App Store indexes text (what matters for a name)
- Three fields are searched per language: **Name (30 characters)**, **Subtitle (30)**, **Keywords (100, comma separated, no spaces)**.
  Words repeated across the three fields add nothing, so each field should add new words.
- Name carries the most weight, but subtitle and keywords are indexed too. Description is NOT indexed on iOS.
- Apple rejects names that stuff keywords, use other companies' marks, or claim prices or rankings ("best", "free", "#1").
- A name can be changed with any app update, so a keyword-heavy start is reversible.
- No search-volume data is available from Apple's public API. Real volume needs Apple Search Ads' keyword tool (free in an
  Apple Search Ads account) or a paid ASO tool. Everything below about demand is therefore a judgement, not a measurement.

## Evidence gathered (public iTunes Search API, US/CA/GB/AU/DE; screening only, not a trademark search)
Competitors for "dyslexia", "dyslexia reader", "dyslexia aid" (US store, rating counts in brackets):
Dyslexia & ADHD: dys reading (98), Dyslexia Reader (0, Health & Fitness), DyslexiaBuddy (11), Lexy: Dyslexia Reading Tutor (320),
MYdys - aid for dyslexia (2), GoLexic (5), ReadGenie: Dyslexia Reading (29), ClearPage: Dyslexia Reader (1), ClearRead - Dyslexia Reader (5),
Text reader dyslexia, Scandys (25), Easy Dyslexia Aid ($2.99, 25), Lexico: A Dyslexia Reading Aid (12), Dyslexia Font: OpenDyslexic (445).
Big general readers that also appear: Speechify (530,271), Voice Dream - Natural Reader (14,561), NaturalReader (9,324), Readability (26,085).
Reading: the dyslexia-specific niche is thin (almost everything under 500 ratings), so a good, well-described app can rank.
The general text-to-speech and EPUB space is crowded and dominated by a few apps. "Visual snow" returns no real competing reader.
"Reading aid" and "aid for dyslexia" are already used in names by existing apps, so that pattern is accepted by App Review.

Names with an exact or near collision in the top 25 results: Quiet Page, Soft Page, ReadAid, Easy Reader, ReadEase, Clear Reader, Plain Read,
Lumo Read, LexiRead, Readwell, Quiet Read, Still Page, Hush Page, Paperlight, Pagewise, Pagely, Readily, Lucid Reader, Serene Reader.
**No exact-name match found in five storefronts** (top 50 each): Calm Page, Cream Reader, Oat Reader, Linen Reader, Gentle Reader, Quiet Reader,
Hush Reader, Mellow Reader, Page Aid, Nordic Reader, Lagom Read, Fika Reader, Oak Page, ReadSoft, Lumen Page, Soft Light Reader, Pale Reader,
Hearth Reader, Pagebloom, Softly Read, Ease Page. Bare brand words are often taken ("Lagom" has several unrelated apps; "Oat", "Fika",
"Hearth", "Linen", "Lumen" too), but a name with a descriptor ("Lagom: Reading Aid") is a different, unique App Store name.
Domain DNS signal (not a registrar check): lagomread.com, lagomreader.com, oatreader.com, creamreader.com, linenreader.com have no DNS record;
lagom.app, pagebloom.com, hearthreader.com, pageaid.com are taken.
Risks to check before committing: trademark search (USPTO, EUIPO, CIPO), the "Calm" family of marks (avoid "Calm ..."), social handles.

## Three ways to structure the store name
- **A. Brand only.** `Lagom` is the Name; the subtitle carries the audience. Cleanest, weakest search.
- **B. Brand + "Reading Aid" (recommended start).** `Lagom: Reading Aid` (18). The name has the words people search ("reading", "aid");
  the subtitle names the audience: `For dyslexia & tired eyes` (25). Nothing in the Name says dyslexia.
- **C. Brand + "Dyslexia Reading Aid".** `Lagom: Dyslexia Reading Aid` (27). Strongest for "dyslexia" searches; the owner would rather avoid it in the name.
  Pattern already used by "Lexico: A Dyslexia Reading Aid" and "MYdys - aid for dyslexia".
Subtitle ideas (<= 30): `For dyslexia & tired eyes` (25), `Dyslexia-friendly text reader` (29), `Read aloud, epub, pdf & more` (28).
Keyword field draft (99): `text to speech,epub,pdf,eye strain,large text,accessible,visual snow,focus,ruler,audiobook,font,txt`.
Localised versions use each language's real word for dyslexia (dyslexie, dislexia, Legasthenie, dysleksja, disleksi, ...), see appstore/metadata.

## Brand shortlist (all free as full phrases in the screens above)
1. **Lagom** (Swedish "just the right amount"): fits the calm Scandinavian look and the idea of comfort. Short, easy to say in every Latin-script language.
   Bare name is crowded, so always ship it with a descriptor. Names: `Lagom: Reading Aid`, `Lagom Reader`.
2. **Oat Reader**: ties to the oat/cream pages; friendly. `Oat Reader: Reading Aid` (23).
3. **Cream Reader**: the palette is the product. `Cream Reader: Dyslexia Aid` (26) if the owner accepts the C pattern.
4. **Mellow Reader** / **Gentle Reader**: soft and descriptive; Gentle has a pre-existing book-club association, check before use.
5. **Nordic Reader**: generic but clear; probably too generic to own.
6. **Page Aid** / **Reading Aid**: pure function names, the "aid" idea; weakest as a brand (generic), strong for search.
Not recommended: anything starting with "Calm" (trademark friction), and "Quiet Page/Read" (existing apps).

## Recommendation
Brand **Lagom** with structure **B**: Name `Lagom: Reading Aid`, Subtitle `For dyslexia & tired eyes`, keywords as above (localised).
Fallback brand: **Oat Reader**. Decide the brand, then the pattern (A, B or C), then run `python3 tools/aso/render.py --brand "<Brand>" --pattern B`
to turn the `{{BRAND}}` templates in appstore/metadata into final files and validate every length limit.
