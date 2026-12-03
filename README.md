# Dyslexia Read (working title)

An offline iPhone and iPad reader built for comfort: short lines, roomy spacing, soft cream and dark
pages, a stepped reading bar, no motion, and read-aloud with a highlighted word. A general
reading-comfort app, **not a medical device**.

- Import: paste, .txt, .md, .epub, .pdf, "Open in" from other apps, and Share -> "Send to reader" (text or a screenshot).
- Listening: lock-screen controls, sleep timer, optional "tired eyes" reminder.
- 27 Latin-script UI languages; Welcome guide and font test in 9 of them.
- Everything stays on the device. No accounts, no analytics, no network.

## Layout
- `Packages/DRCore`: Foundation-only logic (themes, spacing, ruler, EPUB/PDF cleanup, timers, inbox). `swift test` runs on Linux and macOS (456 tests).
- `DyslexiaRead/`: SwiftUI app. `ShareExtension/`: share extension. `project.yml`: xcodegen project.
- `docs/`: `RESEARCH.md` (evidence and exclusions), `CONTRACT*.md`, `COMFORT.md`, `DESIGN.md`, `L10N.md`, `FONTS.md`.
- `tools/l10n`: string-catalog pipeline (`extract.py`, `merge.py`, `lint.py`).
- `ci/ios.yml`: GitHub Actions workflow (move to `.github/workflows/` after `gh auth refresh -h github.com -s workflow`). Runner label `xcode-27` builds with the iOS 27 SDK.

## Status (honest)
The app target (SwiftUI/UIKit/AVFoundation/Vision) was written and reviewed on Linux and has **never been compiled**.
Verified: DRCore tests, UI-free app logic type-check, localisation lint. Next step: run the CI build and fix what the compiler finds.
Translations are machine-written and need native review before release. Needs the Apple Developer account for the App Group (`group.com.dyslexiaread.app`) and signing.
