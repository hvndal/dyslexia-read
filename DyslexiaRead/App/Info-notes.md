# Info.plist, project.yml and asset notes (agent "shell2")

Everything here is something the app shell (`DyslexiaRead/App/*`, `DyslexiaRead/Library/*`) needs from the
project configuration or other agents. The lead owns `project.yml` and `.github/`. `project.yml` excludes
`**/*.md`, so this file is not bundled.

Status: the SwiftUI code is written and **unverified until macOS CI** (no Xcode on the Linux dev box).
`LibraryModel.swift` and `LibraryImport.swift` were also type-checked on Linux against DRCore with a
two-line shim for `String(localized:)` (Apple platforms only) and `AppLanguage`. Every file in `App/` and
`Library/` passes `swiftc -parse`.

## Build and toolchain

- Build with **Xcode 26** (Swift 6.2 compiler, iOS 26 SDK). Deployment target stays **iOS 17.0**, Swift language
  mode 5.9. `Glass.swift` wraps all iOS 26 API in `#if compiler(>=6.2)` and `if #available(iOS 26.0, *)`, so an
  older toolchain still compiles it and iOS 17 to 25 get the solid hairline fallback.
- **Do not set `UIDesignRequiresCompatibility`.** The app draws its own chrome. Opting out of the new system
  design is not needed and could change how `.glassEffect` behaves. Liquid Glass is switched off by the user
  setting `ReaderSettings.glassChrome` and by the system's Reduce Transparency, not by an Info.plist key.
- APIs used that set the floor: `Locale.current.language` (iOS 16), `String(localized:)` (iOS 15),
  `ViewThatFits` (iOS 16), `scrollBounceBehavior` (iOS 16.4), `onChange(of:initial:)` and `focusEffectDisabled`
  (iOS 17). All are below the iOS 17.0 target.

## Fonts (Info.plist `UIAppFonts`, already in project.yml)

The shell sets titles in **Literata** and labels in **Atkinson Hyperlegible** through `ChromeFont`.
`UIAppFonts` must keep listing `Literata-Regular.ttf`, `Literata-Bold.ttf`,
`AtkinsonHyperlegible-Regular.ttf` and `AtkinsonHyperlegible-Bold.ttf`. If a font fails to load, `ChromeFont`
falls back to the system font (serif design for titles), so the app still runs.

Coverage found with fontTools on the bundled files: Literata and Lexend cover Vietnamese horn letters
(U+01A1, U+01B0). **Atkinson Hyperlegible does not** (no U+01A1). In Vietnamese, labels set in Atkinson fall
back to the system font for those glyphs. Polish, Czech, Hungarian (U+0150), Romanian (U+0219) and Turkish
are covered by all three families. Not an error, but worth a screenshot check in `vi` on CI.

## Localisation (needs the i18n agent and the lead)

- `CFBundleDevelopmentRegion` = `en`.
- Add `CFBundleLocalizations` listing the UI locales so the system picks them even if the generated project
  has no `knownRegions` for them:
  `en es fr fr-CA de it pt-BR pt-PT nl sv da nb fi pl cs sk hu ro hr ca tr id ms vi et lv lt`.
  Check on CI by launching with `-AppleLanguages (de)` and reading the Library screen.
- One catalog, `DyslexiaRead/Resources/Localizable.xcstrings`. Keys are the English source text, except the
  explicit keys below. `Localized.swift` looks these up; DRCore's English is only a fallback.

  | Explicit key | English |
  |---|---|
  | `theme.cream.name` / `.blurb`, `theme.oat.*`, `theme.softDark.*`, `theme.warmDark.*` | from `Theme.name` / `Theme.blurb` |
  | `preset.balanced.name` / `.blurb`, `preset.light.*`, `preset.narrow.*` | from `Preset.name` / `Preset.blurb` |
  | `ruler.off.label` / `.blurb`, `ruler.grey.*`, `ruler.shade.*`, `ruler.underline.*`, `ruler.lightbox.*` | from `RulerMode.label` / `.blurb` |
  | `calibration.caveat` | `Calibration.caveat` |
  | `calibration.englishNote` | "Passages are in English." |

- **Plural-sensitive entries** (an integer argument). Give these plural variations in every language that has
  more than one plural form (pl, cs, sk, hr, lv, lt, ro need them; en, es, fr, de, it, pt, nl, sv, da, nb, fi,
  hu, tr, id, ms, vi, et need at most one/other):
  - `%lld words`
  - `%lld words, not started`
  - `%lld words, %lld%% read`
  - `%lld%% read`

  Avoided on purpose: no count appears in "Sample texts added." so it needs no plural forms.
- Other keys with arguments: `Open %@`, `Delete %@`, `Delete “%@”?`, `Keeps %@`, `Deletes %@ for good`,
  `Added “%@”.` (the title is the document title, not translated).
- Plain English keys introduced by the shell (all are string literals passed to SwiftUI or `String(localized:)`):
  Pick a starting point; Tap one to see it on this page. You can change everything later in Settings.;
  Continue; Keeps this setup and opens your library; This app supports reading comfort. It is not a medical
  treatment.; Selected; Applies this setup to the page; Not started; Delete; Asks you to confirm first;
  This cannot be undone.; Cancel; Problem; Dismiss; Dismiss message; Reading the file.; Your texts stay on this
  device. There are no accounts and no tracking.; Library; Settings; Choices shown; Choices hidden; Add a text;
  Paste text; Opens a page where you paste or type text; Import a file (.txt or .md); Opens the Files picker;
  Add sample texts; Adds short example texts you can read right away; Your library is empty; Add a text to start
  reading.; Find my fastest font; A short test of which font you read fastest in.; Title (optional); Title;
  Optional. Leave empty to use the first line; Text to read; Paste or type here; Goes back without saving;
  Save; Adds this text to your library; Device default.
- Model messages built with `String(localized:)` (already-localised `String`s, shown inline): Could not open your
  library storage. Texts will not be saved this time.; Could not read your library.; Could not save. Your device
  may be out of space.; Could not delete that text.; There is no text to add.; Untitled; All the sample texts are
  already in your library.; Sample texts added.; Could not open that file. Try another one.; Paste or type some
  text first.; Could not save that text.; and the four `ImportFailure` messages (too large, empty, unreadable,
  not text).
- First-run sample texts follow `AppLanguage.code` (`Locale.current.language.languageCode`), through
  `LocalizedContent.samples(for:)`. The English Alice excerpt is always included.

## Assets (agents "figma" and "icon")

The shell looks these up by name and **fails soft**: if an image is missing it draws nothing and takes no space.
- `IllustrationOnboarding`: shown on the first-run screen.
- `IllustrationEmptyLibrary`: shown when the library has no texts.
- `IllustrationFinish`: reserved (not used by the shell yet).

Each must be an image set in `Assets.xcassets` with `"template-rendering-intent": "template"` in its
`Contents.json` (single universal SVG or PDF, "Preserve Vector Data" on). The shell also forces template
rendering in code and tints the drawing with the theme's muted colour, so the artwork itself should be one
solid colour on a transparent ground. Roughly 1.5 pt lines, drawn at a height of about 160 pt.

Colour assets: `LaunchBackground` light = `0xF8F4EA`, `AccentColor` light = `0x6B4423` (CONTRACT-R2 section 3).

## Privacy manifest

`ReaderSettings` and `LibraryModel` read and write `UserDefaults`, and `DocumentStore` reads file timestamps.
`PrivacyInfo.xcprivacy` already declares `NSPrivacyAccessedAPICategoryUserDefaults` (`CA92.1`) and
`NSPrivacyAccessedAPICategoryFileTimestamp` (`C617.1`). Nothing new was added by the shell.

## System presentations

The only system UI the app presents is the Files picker (`fileImporter`, in `LibraryView`) and, from the reader
agent, the share sheet if used. No sheets, popovers, alerts or navigation stacks. The system keyboard on the
Paste screen slides in on its own and cannot be turned off from app code. `UIView.setAnimationsEnabled(false)`
and a root `.transaction` that clears animations cover everything the app draws.
