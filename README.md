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
- **Find my fastest font:** short timed passages, wrong answers do not count.
- **Private:** no accounts, no analytics, no tracking. The only online action is the fetch you tap (docs/PRIVACY.md).
- **27 interface languages** (Latin script): en es fr fr-CA de it pt-BR pt-PT nl sv da nb fi pl cs sk hu ro hr ca tr id ms vi et lv lt.
  Welcome guide and font test passages in 9 of them. Machine-written translations: native review needed before release.

## Status
- **Compiles:** GitHub Actions (macOS, Xcode 27, iOS 27 SDK) builds the app and an unsigned Release archive; core tests (807) and the localisation lint pass in CI. Simulator app is attached to each CI run as an artifact.
- **Not yet done:** running it on a real iPhone, iPad or iPhone Duo; TestFlight (needs the Apple Developer account and signing); native-speaker review of the 27 languages; real-UI App Store screenshots (current ones in assets/store are Figma designs).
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
3. **Per language (24 store localisations; Estonian, Latvian and Lithuanian are not offered):** name, subtitle, keywords (100), promotional text, description, what's new,
   support and marketing URLs, copyright. Files: `appstore/final/<locale>/`.
4. **Screenshots for every language's product page:** 6 per language on iPhone 6.9" (1320x2868) and iPad 13" (2064x2752): reading page, comfort filter, soft dark + settings,
   listening, press-and-hold word card, share/import. Real UI in that language (CI screenshot job, planned) plus caption, a small app-name wordmark and a faint `{{STORE_URL}}` line.
5. **Review information and TestFlight:** contact details, notes explaining the share extension, Personal Voice, Open in, fetch-on-tap, background audio; beta description and what to test.
6. **Owner-only tasks:** Apple Developer membership, Paid Apps agreement and banking, App ID and App Group, public privacy and support pages, first compiled build.
7. **Native-speaker review** of every language before submission (all translations are machine-written).

### Instruction for another LLM
Paste the block from **docs/APP_STORE_LISTING.md section 6** into the other model. In short: read the docs, use the brand **Lagom** (pattern B: `Lagom: Reading Aid`), never write treatment or symptom
claims, verify the fields against the live App Store Connect UI, produce `appstore/listing.csv` and a fastlane metadata folder, prepare screenshots for every localisation, do not submit or enter payment
details, and report every field and locale with a status.
