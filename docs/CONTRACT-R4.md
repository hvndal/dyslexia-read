# Contract revision 4 (newest; overrides R1-R3 where they differ)

Owner decisions (2026-12-05): brand **Lagom**, store name `Lagom: Reading Aid`. Pricing: **free download + one-time unlock "Lagom Plus"**
(non-consumable in-app purchase, product id `com.lagomreader.app.plus`, suggested USD 7.99-9.99, launch price 4.99, Family Sharing on). No subscription.
Evidence for this round: docs/RESEARCH.md plus the third brief summarised in docs/RESEARCH.md "Addendum 3" (agent docs7 writes it).

## 1. Typography defaults
- Default `sizePt` 21 (range 16...36). Presets use 20-22.
- **Matched letter heights:** every ReaderFont gets `xHeightRatio` (x-height / em, measured from the bundled TTF with fontTools; system font uses UIFont.xHeight at runtime). The reader scales the point size so the rendered x-height equals what Atkinson Hyperlegible Next would show at `sizePt`. Switching fonts never shrinks the letters.
- Letter spacing cap: `Typo.letterEm` 0.02...0.18.
- New `ReaderSettings.paragraphSpacing` (in line-heights, 0.5...2.0, default 1.0, which with line height 1.5-1.6 gives about 1.5x text size).
- **Spacing density presets** (`SpacingDensity`: compact, open, relaxed; Cai et al. CHI 2024): compact letter 0.02 / line 1.5 / paragraph 0.6; open 0.04 / 1.55 / 0.9; relaxed 0.06 / 1.65 / 1.2. First-run default: relaxed.

## 2. Pages
- New theme `peach` ("Peach", bg 0xF2DCC2, text 0x1C1B18, all labelled pairs >= 4.5, text:bg >= 7). Theme.all: creamWhite, cream, oat, peach, softDark, warmDark.
- On-screen dimmer `ReaderSettings.dimmer` 0...0.6 (a static scrim over the whole app, so hardware brightness can stay higher; zero motion).

## 3. Listening
- Rate range 0.7x...2.0x in 0.05 steps (`ttsRate`), `SpeechPlan.avRate` remapped monotonic and clamped to AVSpeech's valid range.
- Highlight mode `HighlightMode`: sentenceAndWord (default), word, sentence, off. Sentence band = soft tint of theme.speak at about 40% under the whole sentence; word = the existing steady mark. DRCore provides sentence ranges (`TextModel.sentenceRanges` over RenderedText, punctuation-aware incl. abbreviations like "e.g.", "Mr.", decimals).
- **Double-tap a paragraph** starts listening from the start of the tapped sentence. **Back 5 s** button in the listening bar (word-index estimate via SpeechPlan durations).

## 4. Word card, recap, rest
- Word card gets **Look up** (UIReferenceLibraryViewController, the iPhone's offline dictionary; allowed system presentation like the file importer; check `dictionaryHasDefinition(forTerm:)` and hide the button when false).
- **Where was I?** After 15+ minutes away from a document, show a calm card with the last two sentences read before the stop point and the button "Continue". Dismissible; never animated. Setting to turn off.
- **Rest reminder** (opt-in, default off): at a page turn after 20 minutes of reading, a quiet line "Look up and away for 20 seconds" with "Done"; after 45 minutes suggest a longer break. Never mid-sentence.
- Settings note under Eye comfort: "If you often see double, lines swim, or you get headaches while reading, an eye exam can help." (general advice, no diagnosis).

## 5. Opt-in experiments (Settings > Labs, default off, disabled while Comfort filter is on, labelled "No study shows this helps; try it if you like it" or the cited study)
- **One word at a time** (ADHD focus, Moussaoui 2025): centred single word, 180-280 WPM default 220, holds +150 ms after commas, +300 ms after periods, swipe-free buttons Back sentence / Pause, no flashing effects beyond the word swap, mandatory pause prompt every 10 minutes.
- **Bold word starts**: first ~40% of letters of words longer than 3 letters in semibold. Not called "Bionic" (trademark).

## 6. Lagom Plus (StoreKit 2)
- Free: reader, gray bar and other rulers, page colors, spacing, paste and .txt/.md import, read-aloud at 0.7-1.25x with highlight, hear-a-word, look up, recap.
- Plus: EPUB and PDF import, Share extension saves, fetch from link, lock-screen listening and sleep timer, speeds above 1.25x, Comfort filter, Personal Voice, font test, Labs experiments, rest reminder.
- `PurchaseManager` (@Observable, StoreKit 2: Product.products, purchase, Transaction.updates listener, currentEntitlements, AppStore.sync for Restore). Entitlement cached in UserDefaults for offline start. Calm paywall screen (no countdowns, no dark patterns, clear one-time price, Restore, "Family Sharing included"). A `Lagom.storekit` configuration file for testing. Never block reading of text already in the library.
- Share extension: when Plus is not unlocked, it still saves (so nothing is lost) but the app asks to unlock before opening shared items beyond 3 free ones (simple counter). Keep it honest and gentle.
