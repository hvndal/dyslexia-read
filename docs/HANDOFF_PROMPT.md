# Handoff prompt: take Lagom from this repo to the App Store

Paste everything below the line into the other LLM.

---
You are taking over Lagom, a native SwiftUI iOS reading-comfort app, from build to App Store submission prep. Repo (private): github.com/hvndal/dyslexia-read, branch main, tag v0.1.0. Read first: README.md, docs/WHERE_IS_WHAT.md, docs/APP_STORE_LISTING.md (section 6), docs/CONTRACT-R4.md, docs/PRIVACY.md, docs/NAMING.md.

Facts: brand Lagom, store name `Lagom: Reading Aid`, subtitle `For dyslexia & tired eyes`, bundle `com.lagomreader.app` (+ `.share`), App Group `group.com.lagomreader.app`. Free download + one-time non-consumable in-app purchase `com.lagomreader.app.plus` (USD 7.99-9.99, launch 4.99, Family Sharing). 27 UI languages; 24 store localisations. It is a general reading-comfort app, NOT a medical device: never write treatment, cure or symptom claims. Expo is not used; do not rewrite anything.

Hard rules: do not enter or ask for passwords, API keys, payment or banking details in chat; the owner types those into Apple/GitHub themselves. Do not click Submit for Review. Do not store secrets in the repo. Stop and ask the owner whenever a step needs an Apple login, a signature, an agreement or money.

Do, in order:
1. Screenshots: run GitHub Actions workflow `screenshots` (gh workflow run screenshots.yml), download the artifact (27 languages x 6 scenes, iPhone 1320x2868, iPad 2064x2752). Fix clipped labels (French "Confort désactivé" in the reader top bar is cut off; check every language for truncation by viewing the images), commit, rerun until clean. Then compose store images per locale into assets/store/<locale>/ (caption from appstore/final/<locale>/screenshot_captions.txt, small Lagom wordmark, faint {{STORE_URL}} line); keep composites from the real shots, no mock UI.
2. Listing text: `python3 tools/aso/render.py --brand Lagom --pattern B`, fix limit violations, `python3 tools/aso/to_fastlane.py`, keep appstore/listing.csv current.
3. Owner checklist (ask the owner to confirm each is done): Apple Developer membership; Paid Apps agreement; register App IDs and App Group; create the app in App Store Connect; create IAP com.lagomreader.app.plus with localised name/description and a review screenshot; create an App Store Connect API key and add GitHub secrets ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8_BASE64, APPLE_TEAM_ID; host public privacy-policy and support URLs.
4. TestFlight: when the secrets exist, run workflow `testflight` with a build number higher than any prior upload; if signing fails, read the log and fix project.yml/workflow (do not weaken entitlements). Add internal testers; have the owner test on a real iPhone: reading, listening with screen locked, share extension, EPUB/PDF import, press-and-hold word card, comfort filter, Plus purchase in sandbox.
5. App Store Connect entry (by owner or with owner watching): version 1.0, categories Books + Productivity, age rating answers (no medical content), privacy label "Data Not Collected", pricing free, IAP attached to the version, per-locale text and screenshots, review notes from docs/APP_STORE_LISTING.md section 4, manual release. Verify every limit and rule against the live UI and correct the docs where Apple differs.
6. Submission: prepare everything, then tell the owner "ready"; the owner presses Submit for Review.
7. Report a table: every field and locale with status (done, needs native review, needs owner, blocked), plus riskiest claims softened. Translations are machine-written: recommend native review before launch.
