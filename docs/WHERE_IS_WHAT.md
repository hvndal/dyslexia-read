# Where is what (Lagom)

## Map
| Thing | Where |
|---|---|
| App code (SwiftUI) | `DyslexiaRead/` (App, Library, Reader, Settings), share extension `ShareExtension/` |
| Logic (Foundation only, tested on Linux) | `Packages/DRCore/` |
| Project definition | `project.yml` (xcodegen makes the Xcode project in CI) |
| Specs | `docs/CONTRACT*.md` (R5 is newest: version 1.2), research `docs/RESEARCH.md`, `docs/COMFORT.md` |
| Store texts, 24 languages | `appstore/metadata` (templates), `appstore/final` (rendered), `appstore/listing.csv`, `appstore/fastlane` |
| Render store texts | `python3 tools/aso/render.py --brand Lagom --pattern B` |
| One-shot store upload | `.github/workflows/appstore-upload.yml`, `tools/aso/asc_upload.py` (`--version 1.2`; "What's New" goes with every version but 1.0), `tools/aso/set_urls.py` |
| Privacy & support pages | `site/` (`index.html`, `privacy.html`, `support.html`), `tools/publish_pages.sh` |
| Settings, every control and its page | `docs/SETTINGS.md` |
| UI strings | `DyslexiaRead/Resources/Localizable.xcstrings`, pipeline `tools/l10n` |
| Free picture books | words in `tools/books/src/*.md`, pictures in `DyslexiaRead/Resources/Books/<id>/`, rules in `docs/BOOKS.md`. Build and check: `python3 tools/books/build.py [--check]` |
| Fonts | `DyslexiaRead/Resources/Fonts`, `docs/FONTS.md`, check: `tools/fonts/build_fonts.py --verify-only` |
| Japanese, Russian and other scripts: what works, what comes later | `docs/OTHER_SCRIPTS.md` |
| Figma design of 1.2 | file key `4GRJN3EfcNR9gAP6PwmMRu` (all screens, parts, store pictures). The older file `be00zdrpIVzzQCDzI8Ebr0` belongs to 1.0 |
| Codemagic | `codemagic.yaml`: `check` (tests, words, books, build), `store-pictures` (real screens in the connected frames), `testflight` |
| Native screenshots | Codemagic `store-pictures` or GitHub Actions > screenshots: 27 languages x 9 scenes, iPhone 1320x2868 and iPad 2064x2752 |
| Build check | Codemagic `check`; also `.github/workflows/ios.yml` (manual) |
| Screenshots job | `.github/workflows/screenshots.yml`, script `tools/screenshots/shoot.sh`, Debug-only `DyslexiaRead/App/ShotMode.swift` |
| Store pictures | `tools/screenshots/carousel.js` puts real shots into the ten connected frames, captions from `appstore/metadata/<locale>/screenshot_captions.txt`. See `assets/store/README.md` |
| TestFlight upload | `.github/workflows/testflight.yml` (manual, needs the secrets below) |

## Owner tasks (an LLM cannot do these)
1. Apple Developer membership; accept the Paid Apps agreement and banking/tax.
2. In the developer portal register `com.lagomreader.app`, `com.lagomreader.app.share` and App Group `group.com.lagomreader.app`.
3. App Store Connect: create the app, then the in-app purchase `com.lagomreader.app.plus` (non-consumable).
4. App Store Connect > Users and Access > Integrations: create an API key (App Manager). Add GitHub repository secrets (Settings > Secrets > Actions): `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8_BASE64` (the .p8 file, base64), `APPLE_TEAM_ID`. Never paste them in chat.
5. Run Actions > testflight with a build number. Then add testers in TestFlight.
6. Host privacy and support pages at public URLs. Native-speaker review of the translations.

## Known to fix
- Version 1.2 has not been built or seen on a device yet: `docs/REVIEW_NOTES.md` has the order of work.
- Look at the long languages (de, fi, fr, hu) in the first real screenshots for clipped buttons.

## Instruction for another LLM
Read README.md, this file, docs/APP_STORE_LISTING.md (section 6 has the full block), docs/NAMING.md, docs/PRIVACY.md. Brand is Lagom, pattern B. Never claim treatment or symptom benefits; the app is not a medical device. Do not submit for review, enter payment or banking details, or handle credentials: stop and ask the owner. Tasks: (1) run the store pictures job and look at every language; (2) fix the clipped labels listed above and re-run; (3) verify the listing fields in the live App Store Connect UI and update docs where Apple differs; (4) report status per field and locale. Expo/React Native is not used.
