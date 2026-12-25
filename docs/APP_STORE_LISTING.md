# App Store listing: everything to update, per field and per language

Status: brand **Lagom**, store name `Lagom: Reading Aid` (pattern B). Templates in appstore/metadata use `{{BRAND}}`; final files are rendered with
`python3 tools/aso/render.py --brand Lagom --pattern B` into `appstore/final/<locale>/`.
Apple's limits and screenshot sizes change; where this file states a size or limit, **verify it in App Store Connect before uploading**.
Nothing here has been submitted. The app compiles in CI (unsigned); a signed build for TestFlight still needs the owner's Apple Developer account.

## 0. Before the listing can be completed (owner tasks, cannot be done by an LLM)
1. Apple Developer Program membership (USD 99/year), accept the Paid Apps agreement and add banking/tax details (needed for a paid app).
2. Create the App ID and the App Group in the developer portal: bundle id `com.<slug>.app`, extension `com.<slug>.app.share`, group `group.com.<slug>.app`
   (the slug is decided with the name; the code currently uses the working ids from project.yml).
3. A first successful compiled build uploaded to App Store Connect (via TestFlight). Without it there is nothing to attach screenshots to.
4. Host the privacy policy and a support page at public URLs (the GitHub repo is private; use GitHub Pages on a separate public repo, a Carrd/Notion page, or a domain).
   docs/PRIVACY.md is the source text.
5. Decide the price and the name (docs/NAMING.md).

## 1. App-level fields (App Store Connect > App Information / Pricing / Privacy)
| Field | Value or decision | Notes |
|---|---|---|
| Name (localisable, 30) | from `appstore/final/<locale>/name.txt` | pattern B recommended: `<Brand>: Reading Aid` |
| Subtitle (localisable, 30) | `subtitle.txt` | audience line, e.g. "For dyslexia & tired eyes" |
| Primary language | English (U.S.) | |
| Bundle ID / SKU | `com.<slug>.app` / any unique string | permanent once created |
| Primary category | **Books** (suggested) | EPUB reading is core. Alternatives: Education, Productivity. Do NOT use Health & Fitness or Medical (implies treatment). |
| Secondary category | **Productivity** (suggested) | text-to-speech competitors live here |
| Content rights | answer truthfully | app shows user-provided files and optionally fetched public pages; sample texts are original or public domain (Alice, Project Gutenberg). Re-check Apple's wording. |
| Age rating questionnaire | none of the content categories apply | Apple's 2025 questionnaire adds medical/wellness and web-access questions. Answer **no medical or treatment content**. The optional "fetch text from a link" downloads a page's text, it is not a browser: answer the unrestricted-web-access question honestly after reading it; if unsure choose the more cautious answer. |
| Privacy policy URL (required) | public URL from step 0.4 | localisable if you translate it |
| Privacy "nutrition label" | **Data Not Collected** | no accounts, no analytics, no tracking. The one online action (fetch) is user-initiated and sends only the URL the user typed to that site. Personal Voice stays on device. Confirm against docs/PRIVACY.md. |
| Accessibility labels (new product-page section) | declare only what is tested on a device | candidates: VoiceOver (custom actions exist), Larger Text (chrome uses Dynamic Type; reader has its own size control), Dark Interface (soft dark themes), Differentiate Without Color Alone (selected states use words and marks), Sufficient Contrast (tested bounds), Reduced Motion (the app has no motion). Do not claim Voice Control, Captions or Audio Descriptions. |
| Pricing | **Free download** + non-consumable in-app purchase **Lagom Plus** (`com.lagomreader.app.plus`, suggested USD 7.99-9.99, launch 4.99) | create the IAP in App Store Connect > Monetization > In-App Purchases: reference name, product id, price, localised display name and description, review screenshot of the unlock screen; enable Family Sharing on the IAP. |
| Availability | all territories | untick Mac (Apple silicon) and Apple Vision Pro until tested |
| Family Sharing | enable | for paid apps |
| Tax category | App Store software | |
| Export compliance | uses no non-exempt encryption | `ITSAppUsesNonExemptEncryption = false` is already in the Info.plist |

## 2. Per-language version fields (for every store localisation)
Files per locale in `appstore/final/<locale>/`: `name.txt`, `subtitle.txt`, `keywords.txt`, `promotional_text.txt`, `description.txt`, `release_notes.txt`, `screenshot_captions.txt`.
| Field | Limit | Source |
|---|---|---|
| Name | 30 | name.txt |
| Subtitle | 30 | subtitle.txt |
| Keywords | 100, comma separated, no spaces | keywords.txt (no word repeated from name or subtitle) |
| Promotional text | 170, editable without a new review | promotional_text.txt |
| Description | 4000 | description.txt, ends with "A reading-comfort app. Not a medical device." in the language |
| What's New | 4000 | release_notes.txt |
| Support URL | required | public support page |
| Marketing URL | optional | |
| Copyright | `© 2026 <owner name>` | |
| Screenshots | see section 3 | assets/store/<locale>/ |
| App preview video | optional, 15 to 30 s | none yet |

### Locale map
| Our code | App Store Connect localisation | fastlane code | Notes |
|---|---|---|---|
| en | English (U.S.) | en-US | primary. Add English (Canada) `en-CA` with the same text if you want Canadian spelling ("grey", "colour") |
| es | Spanish (Spain) and Spanish (Mexico) | es-ES, es-MX | same neutral text in both unless a native reviewer adapts it |
| fr | French (France) | fr-FR | |
| fr-CA | French (Canada) | fr-CA | |
| de | German | de-DE | |
| it | Italian | it | |
| pt-BR | Portuguese (Brazil) | pt-BR | |
| pt-PT | Portuguese (Portugal) | pt-PT | |
| nl | Dutch | nl-NL | |
| sv | Swedish | sv | |
| da | Danish | da | |
| nb | Norwegian | no | |
| fi | Finnish | fi | |
| pl | Polish | pl | |
| cs | Czech | cs | |
| sk | Slovak | sk | |
| hu | Hungarian | hu | |
| ro | Romanian | ro | |
| hr | Croatian | hr | |
| ca | Catalan | ca | |
| tr | Turkish | tr | |
| id | Indonesian | id | |
| ms | Malay | ms | |
| vi | Vietnamese | vi | |
| et, lv, lt | **not offered as store localisations, as far as we know (verify)** | none | the app UI is translated, but these storefronts show the primary language; keep the files for later |
Translations are machine-written. Have a native speaker review name, subtitle, keywords and description for each language before submission.

## 3. Screenshots for every language's product page
Apple requires screenshots that show the app in use (App Review guideline 2.3.3). Marketing frames with a caption are fine if the screen content is real.
- **Sizes (verify current requirements):** iPhone 6.9 inch 1320x2868 (required if no smaller set is given; 1290x2796 and 1260x2736 are also accepted for 6.9),
  iPad 13 inch 2064x2752 (or 2048x2732). Other sizes are scaled by Apple. PNG or JPEG, no alpha, up to 10 screenshots per device per language.
- **Set per language (10 pictures, since 1.2):** one long scene cut into ten frames, so they connect when someone swipes. 1 crowded page, 2 calm page, 3 listening,
  4 a PDF without clutter, 5 pages or scroll, 6 picture books, 7 study timer, 8 which page is easier, 9 dark page, 10 private. The first three are what search results
  show, so they carry the story on their own.
- **Captions:** 20 lines in `screenshot_captions.txt` for that language: a title (up to 40 characters) and a sentence (up to 100) for each picture.
  No prices on pictures. A paid feature is named as part of Lagom Plus.
- **Real screens:** Codemagic workflow `store-pictures` starts the app in each language and puts the real screens into the frames
  (`tools/screenshots/shoot.sh`, then `carousel.js`). Pictures drawn from the design are for looking only; do not upload them.
- **Where they go:** `assets/store/<locale>/{iphone,iphone-medium,ipad}/NN-name.jpg`. Header, search result and universal picture (optional, iOS 27): `assets/header`,
  `assets/search`, `assets/universal`. Sizes and how to upload: `assets/store/README.md`.
- **iPhone Duo:** needed for every submission from April 2027 (1398 x 2034 folded, 2007 x 2853 open).

## 4. Version, build and review
| Item | Value |
|---|---|
| Version | 1.2 (`MARKETING_VERSION` in `project.yml`) |
| Build | the uploaded build number |
| Version release | manual release after approval |
| App Review: sign-in required | No |
| App Review: contact | first name, last name, phone, email (required) |
| App Review: notes | The app is a reading-comfort reader. No account. Features that need explaining: Share extension (Share > "Send to reader" saves text or reads text from a screenshot using on-device Vision), "Open in" for txt/md/epub/pdf, Personal Voice (optional, asks permission, stays on device), "Fetch from link (online)" (only when tapped, downloads one public page, never in the background), audio background mode (read-aloud continues with the screen locked), "Scan a page" (camera or one chosen photo, read on the device). Full text: docs/REVIEW_NOTES.md. |
| In-app purchases | Lagom Plus (non-consumable), live since 1.0 |
| Custom product pages (later) | up to 35: one per audience, e.g. dyslexia, tired eyes, text to speech, EPUB, with their own screenshots and keywords |
| Product page optimisation (later) | A/B test the icon and first screenshots |

## 5. TestFlight (before submission)
Beta app description, feedback email, test information ("What to test": update over 1.1 with nothing lost, pages and scrolling, picture books, study timer and sounds,
EPUB/PDF import with "Put back", scanning a page, listening with the screen locked, share extension, long-press word card, comfort filter), internal testers first, then an external group (needs Beta App Review). No demo account.

## 6. Instruction for another LLM (copy and paste)
```
You are helping prepare the App Store Connect listing for an iOS reading-comfort app. Repository (private, ask the owner for access): github.com/hvndal/dyslexia-read.
Read first: README.md, docs/APP_STORE_LISTING.md (this checklist), docs/NAMING.md, docs/ASO.md, docs/PRIVACY.md, docs/COMFORT.md.
Rules: the app is a general reading-comfort app, NOT a medical device. Never write treatment, cure, symptom-reduction or diagnosis claims; the audience may be named
(dyslexia, tired or light-sensitive eyes) but benefits are described as comfort. The app name is chosen: use Lagom. Do not invent features:
only describe what docs/COMFORT.md and the repository implement, and say so when something is unverified (the app compiles in CI but has not run on a device yet).
Do not submit anything for review and do not enter payment or banking details; stop and ask the owner for anything that needs credentials, signatures or money.
Tasks:
1. Run `python3 tools/aso/render.py --brand "<Brand>" --pattern <A|B|C>` (after the owner gives the name) and fix any limit violation (name 30, subtitle 30, keywords 100, promo 170, description 4000).
2. Verify every field of section 1 and 2 of docs/APP_STORE_LISTING.md in the current App Store Connect UI (limits, categories, age-rating and privacy questions, accessibility labels, localisation list) and correct the doc where Apple's current rules differ.
3. Enter or prepare for entry, per store localisation in the locale map, name, subtitle, keywords, promotional text, description, what's new, support/marketing/privacy URLs, copyright.
   Produce a single CSV (appstore/listing.csv: locale, field, value, length, limit, status) so the owner can paste or script it, and a fastlane `deliver` metadata folder via `python3 tools/aso/to_fastlane.py`.
4. Screenshots for every localisation: follow section 3. Produce the real-UI screenshots via the CI screenshot job if it exists; otherwise list exactly what is missing. Keep the subtle brand and {{STORE_URL}} layers.
5. Report a table of every field and locale with status (done, needs native review, needs owner, blocked) and the riskiest claims you removed or softened. Be honest about anything you could not verify.
```
