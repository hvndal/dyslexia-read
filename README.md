# Lagom (store name: Lagom: Reading Aid)

An offline iPhone and iPad reader built for comfort and for tired eyes: short lines, roomy spacing, near-white cream and soft dark pages,
a stepped reading bar, nothing that moves by itself, and read-aloud with the spoken word highlighted. A general reading-comfort app, **not a medical device**.
Name: **Lagom** (owner decision 2026-12-05; evidence in docs/NAMING.md). Bundle id `com.lagomreader.app`.

## What it does
- **Read:** pages or scrolling, both without anything moving by itself; cream white, soft cream, oat, peach, soft dark and warm dark pages; 14 fonts; line length
  25-60 characters; coupled letter, word and line spacing; gray reading bar (also shade, underline, gentle focus); accent-aware line height; margin guide;
  chapters, search in the text, saved places.
- **Free picture books:** stories, art, nature, space and places, inside the app, in English (docs/BOOKS.md).
- **Study:** a timer with rounds and breaks, or one chapter; optional quiet sounds. White, pink, brown and green noise are free; rain, stream, waves, wind, fan,
  train, night and pulse are Lagom Plus. No streaks, no scores. Never call it "Pomodoro": that is a registered trademark.
- **Try:** two pages, keep the easier one; and the timed font test.
- **Comfort filter:** one tap on/off. A soft rose or amber tint, a little dimming, fine still grain and a gentle focus band, kept as a saved profile. Experimental.
- **Listen:** read-aloud with the spoken word highlighted, lock-screen controls, sleep timer, optional tired-eyes reminder, Personal Voice (your own voice, on device).
- **Press and hold a word** to hear it and see it large, split into syllables (the fix for b/d style mix-ups).
- **Bring text in:** paste, .txt, .md, .epub, .pdf, scan a page with the camera, "Open in" from other apps, Share -> "Send to reader" (text, or a screenshot read on the
  device), and an optional "Fetch from link (online)" for public pages and X posts. Facebook blocks apps from reading posts, so share the text or a screenshot instead.
- **Clean books and PDFs:** page numbers, running headings, copyright pages, contents and other clutter are left out, shown, and put back with one tap.
- **Library:** a shelf of covers, taken from the EPUB itself or a PDF's first page when it has a picture; otherwise the title.
- **Natural voice (optional, free):** an on-device computer voice, about 400 MB, downloaded only when asked (docs/NATURAL_VOICE.md). Not on phones with little memory.
- **Plain reader:** one switch for an ordinary book-app look; the previous settings come back when it is turned off.
- **Numbers:** press and hold to see one grouped and written in words.
- **Welcome:** five skippable steps that set the page up from what the reader taps.
- **Private:** no accounts, no analytics, no tracking. The only online actions are the ones you tap: fetching a link and downloading the natural voice (docs/PRIVACY.md).
- **27 interface languages** (Latin script): en es fr fr-CA de it pt-BR pt-PT nl sv da nb fi pl cs sk hu ro hr ca tr id ms vi et lv lt.
  Machine-written translations: a native speaker should read them. Texts in other scripts can be opened and read; the app's own words are not translated for them yet.

## Website and previews

The live pages are https://www.mander.tech/apps/lagom, with `/privacy` and `/support`; they are not made from this repository. A small product site of our own is in `site/`
(what it is, a look inside, privacy and questions). Open `site/index.html`; it needs no build step and is not hosted anywhere public.

The screens in `site/img` are **preview drawings, not screenshots** of the app. Do not upload them to the App Store. Redraw them with `node tools/screenshots/mockups.js` (needs Playwright and ffmpeg).

**How it works, with one book:**

![Six steps: meet Lagom, say what is hard, pick a book, keep your place, hold a word, or listen. Preview drawings.](site/img/story.png)

## Building on Codemagic

`codemagic.yaml` has three workflows. Pick the branch, then start:

- `check`: words, books, core tests and a simulator build. No Apple account needed. Start here.
- `store-pictures`: starts the app in the simulator, takes the real screens and puts them into the connected App Store frames. Choose the languages; uploading is off
  unless you turn it on, and it never submits anything.
- `testflight`: signs and uploads to TestFlight. Needs the variables described at the top of the file.

## Status

- **1.0 and 1.1 are live in the App Store.** Real people use the app: read section 0 of docs/CONTRACT-R5.md before changing anything that is stored.
- **Version 1.2 (branch `claude/loving-gauss-vpekqj`) is written, not built.** The core package is tested on Linux, and the app's Swift files were type-checked against a
  hand-made copy of Apple's interfaces. No compiler from Apple and no phone has seen it yet. Order of work: docs/REVIEW_NOTES.md.
- **Before release:** the live privacy page must mention the camera and photos (docs/REVIEW_NOTES.md, step 4), and the voice licence's use restrictions belong in the app's
  terms (docs/NATURAL_VOICE.md).
- **Pricing:** free download plus the one-time **Lagom Plus** unlock (`com.lagomreader.app.plus`, Family Sharing). Recommended: USD 7.99, one payment, no subscription.
  Free stays free: nothing that was free in 1.1 may become paid. Free: the reader in both layouts, rulers, page colors, spacing, fonts, picture books, study timer with four
  noises, Try, paste/.txt/.md, read-aloud up to 1.25x, hear-a-word, look up, comfort filter, reminders. Plus: EPUB/PDF, scanning a page, eight more sounds, share extension
  beyond three saves, fetch link, lock-screen listening and sleep timer, faster speech, Personal Voice, Labs.
- Research basis and exclusions: docs/RESEARCH.md. Plain-language explanation: docs/COMFORT.md.

## Layout
- `Packages/DRCore` Foundation-only logic (themes, comfort filter, spacing, ruler, EPUB/PDF/article extraction, timers, inbox). Builds and tests on Linux and macOS.
- `DyslexiaRead/` SwiftUI app. `ShareExtension/` share extension. `project.yml` xcodegen project (iOS 17+ target, built with the newest SDK).
- `appstore/` store texts per language with `{{BRAND}}` placeholders; `tools/aso` renders and validates them. `assets/` icon, Figma exports, store screenshots.
- `docs/` CONTRACT*.md (build rules), RESEARCH.md, COMFORT.md, DESIGN.md, FONTS.md, L10N.md, PRIVACY.md, NAMING.md, ASO.md, APP_STORE_LISTING.md.
- `tools/l10n` string-catalog pipeline (`extract.py`, `merge.py`, `lint.py`). `tools/books` the free books. `tools/fonts` the font checks. `tools/fetch_onnx.sh` fetches the
  natural voice's engine before a build. `.github/workflows/ios.yml` the GitHub Actions workflow (see below).

## Build
1. **Needs macOS and Xcode.** The SwiftUI app cannot run on a Windows or Linux PC. What a PC can run: the core tests (`swift test` in `Packages/DRCore`, Swift for Windows or Linux).
2. **Cloud build without owning a Mac:** GitHub Actions on a macOS runner (`.github/workflows/ios.yml`, enabled) runs on every push. The workflow runs the core tests, the localisation lint, `xcodegen generate` and an unsigned simulator build and release archive with the iOS 27 SDK (`xcode-27` runner).
3. **Phone or TestFlight needs signing:** an Apple Developer account, the App Group `group.<bundle prefix>.app`, and a signing setup (App Store Connect API key in CI or Xcode on a Mac).
4. **Expo / React Native** is NOT used. It would be a full rewrite in another language. It is only worth it if the owner wants cloud iOS builds from a PC without macOS CI. Say "go" first.

## App Store listing: everything to update
Full detail, field limits, the locale map and the screenshot plan are in **docs/APP_STORE_LISTING.md**. Summary:
1. Name and price are decided (Lagom, free + Lagom Plus). Re-render after any text change: `python3 tools/aso/render.py --brand Lagom --pattern B`.
2. **App Information:** name, subtitle, categories (Books + Productivity suggested, never Health), privacy policy URL, content rights, age rating answers (no medical content),
   privacy label "Data Not Collected", accessibility labels (only what is tested), pricing and territories, Family Sharing, export compliance.
3. **Per store localisation (28; Estonian, Latvian and Lithuanian are not offered):** name, subtitle, keywords (100), promotional text, description, what's new,
   support and marketing URLs, copyright. Files: `appstore/fastlane/metadata/<code>/`.
   Keywords differ by market: US, UK, Canadian and Australian English, Spain and Mexico, France and French Canada, Brazil and Portugal each have their own.
   Overrides are in `appstore/keyword_variants/<code>.txt`; rebuild with `python3 tools/aso/to_fastlane.py`. They have not been checked against search-volume data.
   Only the US reads the US line. The UK line also counts in most other countries, Canada reads its own, and Australia and New Zealand read theirs plus the UK one,
   so the Australian line holds other words on purpose.
4. **Screenshots for every language's product page:** 10 connected pictures per language on iPhone 6.9" (1320x2868) and iPad 13" (2064x2752), made from real screens
   (`tools/screenshots/shoot.sh`, `tools/screenshots/carousel.js`; docs/APP_STORE_LISTING.md section 3).
5. **Review information and TestFlight:** contact details, notes explaining the share extension, Personal Voice, Open in, fetch-on-tap, background audio; beta description and what to test.
6. **Owner-only tasks:** Apple Developer membership, Paid Apps agreement and banking, App ID and App Group, public privacy and support pages, first compiled build.
7. **Native-speaker review** of every language before submission (all translations are machine-written).

### Instruction for another LLM
Paste the block from **docs/APP_STORE_LISTING.md section 6** into the other model. In short: read the docs, use the brand **Lagom** (pattern B: `Lagom: Reading Aid`), never write treatment or symptom
claims, verify the fields against the live App Store Connect UI, produce `appstore/listing.csv` and a fastlane metadata folder, prepare screenshots for every localisation, do not submit or enter payment
details, and report every field and locale with a status.
