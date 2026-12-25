# Texts in other scripts, and languages for later

## What 1.2 does

People can already add texts in any script. 1.2 makes them read properly:

- **Japanese, Chinese, Thai** have no spaces between words. When such a text is added, the app marks where words start (invisible, U+200B) and remembers that in `Document.segmentation`. Listening, the guide and the saved place then work word by word. Texts people have already are never cut again: a saved place is a word number.
- **Russian, Ukrainian, Greek, Korean** work as they are.
- **Old text files** in Japanese and Russian encodings open as readable text.
- **Arabic, Hebrew, Hindi**: letters stay joined and lines run in the right direction. Only the page; the app around it is not mirrored.

Code: `Segmentation`, `PhraseModel`, `ScriptProfile`, `LegacyText` in `Packages/DRCore`. Data: `DyslexiaRead/Resources/Phrases` (the BudouX models, Apache License 2.0, 168 KB). Tests: `SegmentationTests`, `ImportOtherScriptsTests` (PDF and EPUB clean-up, search and chapters in five scripts).

The app, the store page and the free books are not in these languages. That is the work below.

## In which order

| | Language | Why | Open question |
|---|---|---|---|
| 1 | Japanese | Large App Store market, asked for by the owner | a native reader for every text |
| 2 | Korean | Has spaces, so reading already works; one plural form | sales |
| 3 | Chinese, Traditional | Taiwan, Hong Kong, Macau; reuses the Japanese work | sales |
| 4 | Chinese, Simplified | the same work again | does China mainland ask this app for a filing number? |
| 5 | Russian | Reading works. In Russia itself people can only pay from money that is already in their Apple balance ([Apple](https://support.apple.com/en-gb/126891)), so it pays through Russian readers elsewhere | sales in Kazakhstan, Israel, Germany and others |
| 6 | Ukrainian, Greek | little technical work, small markets | sales |
| 7 | Hebrew, then Arabic | need mirrored screens | is there an Arabic system voice? |
| 8 | Thai | words are found already | sales |

Before choosing, look at Lagom's own sales by country in App Store Connect. No sales figures were checked.

## What one language needs

1. The app's words: `tools/l10n/batch.py out DIR --locale ja`, a native translator, `batch.py in`. Add the language to `locales.py` with its plural forms, to `project.yml` and to `infoplist.json`.
2. Store page (`appstore/metadata/<locale>`): texts, 20 captions, keywords. Pictures come from the `store-pictures` job.
3. Fonts: `ReaderFont.unsupportedLanguages` and `defaultId(for:)` hide fonts without the letters. For Japanese use the system font (BIZ UDGothic can be downloaded by iOS, so it adds nothing to the app). For Russian, Literata has the letters; Atkinson and Lexend do not, so `ChromeFont.label` needs the system font.
4. `tools/screenshots/carousel.js` needs a font with the letters, and for Japanese and Chinese line breaks without spaces.
5. `Content_<language>.swift`: the short texts, the passages for the font test, the texts for Try.
6. Japanese only: lines should break at phrase starts (`shouldBreakLineByWordBeforeCharacterAt`), the text needs a language tag for the right letter shapes, and the word card should look up the part before the particle.

## Not checked on a device

Joined Arabic and Hindi letters, highlight and guide on right-to-left lines, Japanese letter shapes on a phone set to English, the time to mark a long novel on an old iPhone (0.26 s on a computer). Known weak spots: a phrase is sometimes cut in the wrong place, which only moves the edge of the highlight. Lao, Khmer and Burmese are cut at spaces and punctuation only.
