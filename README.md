# Lagom (store name: Lagom: Reading Aid)

An offline iPhone and iPad reader built for comfort and for tired eyes: short lines, roomy spacing, near-white cream and soft dark pages,
a stepped reading bar, no motion, and read-aloud with the spoken word highlighted. A general reading-comfort app, **not a medical device**.
Name: **Lagom** (owner decision 2026-12-05; evidence in docs/NAMING.md). Bundle id `com.lagomreader.app`.

## What it does
- **Read:** paged reader (no scrolling, no animation), cream white / soft cream / oat / soft dark / warm dark pages, line length 25-60 characters,
  coupled letter/word/line spacing, gray reading bar (also shade, underline, gentle focus), accent-aware line height, margin guide.
- **Comfort filter:** one tap on/off. A soft rose or amber tint, a little dimming, fine still grain and a gentle focus band, kept as a saved profile. Experimental.
- **Listen:** read-aloud with the spoken word highlighted, lock-screen controls, sleep timer, optional tired-eyes reminder, Personal Voice (your own voice, on device).
- **Press and hold a word** to hear it and see it large, split into syllables (the fix for b/d style mix-ups).
- **Bring text in:** paste, .txt, .md, .epub, .pdf, "Open in" from other apps, Share -> "Send to reader" (text, or a screenshot read on the device),
  and an optional "Fetch from link (online)" for public pages and X posts. Facebook blocks apps from reading posts, so share the text or a screenshot instead.
- **Library:** a shelf of covers, taken from the EPUB itself or a PDF's first page when it has a picture; otherwise the title.
- **Natural voice (optional, free):** an on-device computer voice, about 400 MB, downloaded only when asked (docs/NATURAL_VOICE.md). Not on phones with little memory.
- **Plain reader:** one switch at the end of "More settings" for an ordinary book-app look; the previous settings come back when it is turned off.
- **Numbers:** press and hold to see one grouped and written in words.
- **Onboarding:** three skippable steps, with a short silent intro video.
- **Find my fastest font:** short timed passages, wrong answers do not count.
- **Private:** no accounts, no analytics, no tracking. The only online actions are the ones you tap: fetching a link and downloading the natural voice (docs/PRIVACY.md).
- **27 interface languages** (Latin script): en es fr fr-CA de it pt-BR pt-PT nl sv da nb fi pl cs sk hu ro hr ca tr id ms vi et lv lt.
  Welcome guide and font test passages in 9 of them. Machine-written translations: native review needed before release.

## Website and previews

A three-page product site is in `site/` (what it is, a look inside, privacy and questions). Open `site/index.html`; it needs no build step and is not hosted anywhere public.

The screens in `site/img` are **preview drawings, not screenshots** of the app. Do not upload them to the App Store. Redraw them with `node tools/screenshots/mockups.js` (needs Playwright and ffmpeg).

**How it works, with one book:**

![Six steps: meet Lagom, say what is hard, pick a book, keep your place, hold a word, or listen. Preview drawings.](site/img/story.png)

## Building on Codemagic

`codemagic.yaml` has two workflows. Add this repository as an app in Codemagic, pick the branch, then start:

- `check`: core tests and a simulator build. No Apple account needed. Start here.
- `testflight`: signs and uploads to TestFlight. Needs the variables described at the top of the file.

## Status

**Next step: first build on 1 January 2027.** On Codemagic, run the `check` workflow on branch `claude/funny-hawking-tqn62z` (GitHub Actions is blocked by a billing problem). Fix any compile errors, then run `testflight` and take real screenshots. The repository stays private.
- **The newest code has not been compiled.** GitHub Actions is not starting jobs (account billing or spending limit). The library shelf, plain reader, natural voice, new onboarding and voice settings have never been built or run. The core package tests pass on Linux and the app's Swift files parse.
- **Not yet done:** fixing the build; running on a real iPhone or iPad; TestFlight; native-speaker review of the 27 languages; real app screenshots. The images in `assets/store` are Figma designs and do not show the new screens. When the build works, run Actions > screenshots, then `tools/screenshots/compose.py`.
- **Before release:** add the voice licence's use restrictions to the app's terms (docs/NATURAL_VOICE.md).
- **Pricing:** free download plus one-time **Lagom Plus** unlock (`com.lagomreader.app.plus`, suggested USD 7.99-9.99, launch 4.99, Family Sharing). Free: reader, rulers, page colors, spacing, paste/.txt/.md, read-aloud up to 1.25x, hear-a-word, look up, recap. Also free: Comfort filter, font test, rest reminder, numbers in words. Plus: EPUB/PDF, share extension, fetch link, lock-screen listening and sleep timer, faster speeds, Personal Voice, Labs. Spec: docs/CONTRACT-R4.md.
- Research basis and exclusions: docs/RESEARCH.md. Plain-language explanation: docs/COMFORT.md.

## Layout
- `Packages/DRCore` Foundation-only logic (themes, comfort filter, spacing, ruler, EPUB/PDF/article extraction, timers, inbox). Builds and tests on Linux and macOS.
- `DyslexiaRead/` SwiftUI app. `ShareExtension/` share extension. `project.yml` xcodegen project (iOS 17+ target, built with the newest SDK).
- `appstore/` store texts per language with `{{BRAND}}` placeholders; `tools/aso` renders and validates them. `assets/` icon, Figma exports, store screenshots.
- `docs/` CONTRACT*.md (build rules), RESEARCH.md, COMFORT.md, DESIGN.md, FONTS.md, L10N.md, PRIVACY.md, NAMING.md, ASO.md, APP_STORE_LISTING.md.
- `tools/l10n` string-catalog pipeline (`extract.py`, `merge.py`, `lint.py`). `.github/workflows/ios.yml` the GitHub Actions workflow (see below).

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
4. **Screenshots for every language's product page:** 6 per language on iPhone 6.9" (1320x2868) and iPad 13" (2064x2752): reading page, comfort filter, soft dark + settings,
   listening, press-and-hold word card, share/import. Real UI in that language (CI screenshot job, planned) plus caption, a small app-name wordmark and a faint `{{STORE_URL}}` line.
5. **Review information and TestFlight:** contact details, notes explaining the share extension, Personal Voice, Open in, fetch-on-tap, background audio; beta description and what to test.
6. **Owner-only tasks:** Apple Developer membership, Paid Apps agreement and banking, App ID and App Group, public privacy and support pages, first compiled build.
7. **Native-speaker review** of every language before submission (all translations are machine-written).

### Instruction for another LLM
Paste the block from **docs/APP_STORE_LISTING.md section 6** into the other model. In short: read the docs, use the brand **Lagom** (pattern B: `Lagom: Reading Aid`), never write treatment or symptom
claims, verify the fields against the live App Store Connect UI, produce `appstore/listing.csv` and a fastlane metadata folder, prepare screenshots for every localisation, do not submit or enter payment
details, and report every field and locale with a status.
