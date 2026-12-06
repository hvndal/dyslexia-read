# Where is what (Lagom)

## Map
| Thing | Where |
|---|---|
| App code (SwiftUI) | `DyslexiaRead/` (App, Library, Reader, Settings), share extension `ShareExtension/` |
| Logic (Foundation only, tested on Linux) | `Packages/DRCore/` |
| Project definition | `project.yml` (xcodegen makes the Xcode project in CI) |
| Specs | `docs/CONTRACT*.md` (R4 is newest), research `docs/RESEARCH.md`, `docs/COMFORT.md` |
| Store texts, 27 languages | `appstore/metadata` (templates), `appstore/final` (rendered), `appstore/listing.csv`, `appstore/fastlane` |
| Render store texts | `python3 tools/aso/render.py --brand Lagom --pattern B` |
| One-shot store upload | `.github/workflows/appstore-upload.yml`, `tools/aso/asc_upload.py`, `tools/aso/set_urls.py` |
| Privacy & support pages | `site/` (`index.html`, `privacy.html`, `support.html`), `tools/publish_pages.sh` |
| UI strings | `DyslexiaRead/Resources/Localizable.xcstrings`, pipeline `tools/l10n` |
| Figma designs | file key `be00zdrpIVzzQCDzI8Ebr0`, exports in `assets/figma`, design store shots in `assets/store` |
| Native screenshots | GitHub Actions > screenshots > artifact `screenshots` (27 languages x 6 scenes, iPhone 1320x2868 and iPad 2064x2752). Copy of the first run: `/mnt/storage/Downloads/lagom-shots/shots` |
| Build check | `.github/workflows/ios.yml` (every push) |
| Screenshots job | `.github/workflows/screenshots.yml`, script `tools/screenshots/shoot.sh`, Debug-only `DyslexiaRead/App/ShotMode.swift` |
| Store screenshot composer | `tools/screenshots/compose.py` (composes real shots into `assets/store/<locale>/`) |
| TestFlight upload | `.github/workflows/testflight.yml` (manual, needs the secrets below) |

## Owner tasks (an LLM cannot do these)
1. Apple Developer membership; accept the Paid Apps agreement and banking/tax.
2. In the developer portal register `com.lagomreader.app`, `com.lagomreader.app.share` and App Group `group.com.lagomreader.app`.
3. App Store Connect: create the app, then the in-app purchase `com.lagomreader.app.plus` (non-consumable).
4. App Store Connect > Users and Access > Integrations: create an API key (App Manager). Add GitHub repository secrets (Settings > Secrets > Actions): `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8_BASE64` (the .p8 file, base64), `APPLE_TEAM_ID`. Never paste them in chat.
5. Run Actions > testflight with a build number. Then add testers in TestFlight.
6. Host privacy and support pages at public URLs. Native-speaker review of the translations.

## Known to fix
- French: the reader button "Confort désactivé" is clipped at the right edge. Check the other long languages in the screenshot artifact for the same.
- Store screenshots must be composed from the native shots (caption, wordmark, `{{STORE_URL}}`); the Figma ones are English only.
- Plural warning for "%lld words, %lld%% read" (harmless).

## Instruction for another LLM
Read README.md, this file, docs/APP_STORE_LISTING.md (section 6 has the full block), docs/NAMING.md, docs/PRIVACY.md. Brand is Lagom, pattern B. Never claim treatment or symptom benefits; the app is not a medical device. Do not submit for review, enter payment or banking details, or handle credentials: stop and ask the owner. Tasks: (1) trigger the screenshots workflow, download the artifact, compose store images per locale (caption from `appstore/final/<locale>/screenshot_captions.txt`, small Lagom wordmark, faint `{{STORE_URL}}`) into `assets/store/<locale>/`; (2) fix the clipped labels listed above and re-run; (3) verify the listing fields in the live App Store Connect UI and update docs where Apple differs; (4) report status per field and locale. Expo/React Native is not used.
