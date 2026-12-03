# Build contract (iOS only)

Product: **Dyslexia Read** (working title; `APP_NAME` lives in `DRCore/Brand.swift`).
Offline iPhone + iPad reader for adults with developmental dyslexia and/or Visual Snow Syndrome.
Research basis and exclusions: `docs/RESEARCH.md`. A web prototype of the same logic lives in the
git-ignored `web-reference/src/lib/*.ts` and may be ported. It is not shipped.

Audience: global, US/Canada first. Sample text and examples must be English, currency/locale neutral.

## Environment facts
- Dev box is **Linux, no Xcode**. Only `Packages/DRCore` (Foundation-only) compiles and tests here:
  `export PATH=/mnt/storage/dev/tools/swift/usr/bin:$PATH; cd Packages/DRCore; swift test --scratch-path /mnt/storage/dev/tools/shots/.build-<yourname>`
  Use your **own `--scratch-path`** so parallel agents do not lock each other.
- App-target code (SwiftUI/UIKit/AVFoundation) cannot be compiled here. It is compiled by macOS CI later.
  Write it conservatively: iOS 17 SDK, Swift 5.9 language mode, well-known APIs only, no guessing at
  signatures. Never claim UI code "compiles". Say "written, unverified until CI".
- Storage rule: downloads and large files go under `/mnt/storage/Downloads` (never `/tmp` for big files).
- **Do not run `git commit`, `git push` or create remotes.** The lead commits. Do not edit files you do not own.

## Layout and ownership
```
Packages/DRCore/Package.swift                    lead (done)
Packages/DRCore/Sources/DRCore/*.swift           agent "core"
Packages/DRCore/Sources/DRCore/Content/*.swift   agent "content"
Packages/DRCore/Tests/DRCoreTests/*.swift        agent "core" (content agent adds ContentTests.swift)
DyslexiaRead/App/*                               agent "shell"   (entry point, router, theme env, onboarding)
DyslexiaRead/Library/*                           agent "shell"   (library, paste, import, LibraryModel)
DyslexiaRead/Reader/*                            agent "reader"
DyslexiaRead/Settings/*                          agent "settingsui" (settings screen, calibration screen)
DyslexiaRead/Resources/Fonts/*                   agent "fonts"
DyslexiaRead/Resources/Assets.xcassets/*         agent "icon"
docs/FONTS.md, tools/fonts/*                     agent "fonts"
docs/DESIGN.md                                   agent "figma"
assets/*                                         agents "figma" and "icon"
project.yml, .github/*                           lead
```
The Xcode project is generated from `project.yml` (xcodegen) on CI. Every `.swift` file under
`DyslexiaRead/` is compiled into one app target that imports `DRCore`.

## Hard UI rules (all app code)
These come from the research (docs/RESEARCH.md). Reviewers will grep for violations.
1. **Zero motion.** Never use `withAnimation`, `.animation(`, `.transition(`, `UIView.animate`,
   `CABasicAnimation`, `.symbolEffect`, `matchedGeometryEffect`, `ProgressView` spinners, or auto-scrolling.
   No `NavigationStack`, `.sheet`, `.fullScreenCover`, `.popover`, `.alert` for in-app flows: use a single
   router in `RootView` that swaps screens instantly (system file picker and share sheet are the only allowed
   system presentations). `AppDelegate`/`App` calls `UIView.setAnimationsEnabled(false)` and the root view
   applies `.transaction { $0.animation = nil }`.
2. **No pointer-following.** No `DragGesture`, no pan, no continuous scroll in the reader. A page is shown by
   swapping which page is visible. The ruler moves one line at a time, only on a tap of a step button, a
   hardware-keyboard key, or a VoiceOver custom action.
3. **Colours** only from `Theme`. Never `.white`, `.black`, `Color.primary` or system backgrounds. Every screen
   paints its theme background edge to edge (including safe areas). Root applies
   `.preferredColorScheme(theme.dark ? .dark : .light)`.
4. **Touch targets** at least 44x44 pt. Chrome text uses Dynamic Type (`.font(.body)` etc.). Reader body text
   uses `ReaderSettings.sizePt`, not Dynamic Type.
5. **Privacy.** No network calls, no analytics, no accounts, no third-party SDKs. Local files only.
6. **Medical wording.** Never say the app treats, cures or diagnoses anything. Use "reading comfort" language.
   Where research is cited in-app, say "studies suggest" and name the evidence strength (see RESEARCH.md).
7. **Accessibility.** Every control has an accessibility label. The reader page exposes the page text to
   VoiceOver and has custom actions "Next page", "Previous page", "Next line", "Previous line".
8. Chrome strings are short and plain English (reading level about grade 6), left aligned, no all-caps.

## DRCore public API (module `DRCore`, all `public`, `Sendable` where it makes sense)
Colours are `UInt32` hex `0xRRGGBB` so the package has no UI dependency. The app converts with
small `Color(hex:)` / `UIColor(hex:)` extensions that **agent "shell" owns** in
`DyslexiaRead/App/ColorHex.swift`.

```swift
public enum Brand { public static let appName = "Dyslexia Read" }

public enum Contrast {
    public static func luminance(_ hex: UInt32) -> Double
    public static func ratio(_ a: UInt32, _ b: UInt32) -> Double          // WCAG 2.x
    public static func mix(_ fg: UInt32, _ bg: UInt32, alpha: Double) -> UInt32   // fg over bg
}

public struct Theme: Identifiable, Equatable, Sendable {
    public let id: String, name: String, blurb: String
    public let dark: Bool
    public let bg, text, muted, surface, bar, speak, accent, accentText: UInt32
    public static let cream, softDark, warmDark: Theme
    public static let all: [Theme]
    public static func byId(_ id: String) -> Theme
    public static let minDimmedContrast: Double            // 4.5
    public var maxDimAlpha: Double { get }                  // largest Lightbox alpha keeping dimmed text >= 4.5:1
}
// cream   bg 0xF3EDE2 text 0x1F1F1F      softDark bg 0x222222 text 0xD4D4D4      warmDark bg 0x2A2622 text 0xD8D0C4
// Never pure 0xFFFFFF/0x000000. Dark themes keep text:bg contrast within 9...12. All text/bg pairs >= 4.5.

public enum Typo {
    public static let letterEm: ClosedRange<Double>      // 0.02...0.12
    public static let lineHeight: ClosedRange<Double>    // 1.5...1.7
    public static let cpl: ClosedRange<Int>              // 25...55
    public static let sizePt: ClosedRange<Int>           // 16...30
    public static func wordSpacingEm(letterEm: Double) -> Double      // extra CSS-style word gap, >= 0.16, keeps gap >= 3.5x letter gap
    public static func wordToLetterRatio(letterEm: Double) -> Double  // visible word gap / letter gap, must be >= 3.5
}

public struct ReaderFont: Identifiable, Equatable, Sendable {
    public let id: String, name: String
    public let regular: String?, bold: String?     // PostScript names of bundled OFL fonts; nil = system font
    public static let all: [ReaderFont]            // atkinson, lexend, literata, system  (in this order)
    public static func byId(_ id: String) -> ReaderFont
}
// PostScript names the fonts agent must produce: AtkinsonHyperlegible-Regular/-Bold, Lexend-Regular/-Bold, Literata-Regular/-Bold

public enum RulerMode: String, CaseIterable, Codable, Identifiable, Sendable { case off, grey, shade, underline, lightbox
    public var label: String; public var blurb: String }

public struct ReaderSettings: Codable, Equatable, Sendable {
    public var themeId: String            // "cream"
    public var fontId: String             // "atkinson"
    public var sizePt: Int                // 20
    public var cpl: Int                   // 45   target characters per line
    public var letterEm: Double           // 0.05
    public var lineHeight: Double         // 1.6
    public var ruler: RulerMode           // .grey
    public var lightboxDim: Double        // 0.35, always <= theme.maxDimAlpha
    public var marginGuide: Bool          // false
    public var grain: Bool                // false   static grain, lab feature
    public var grainOpacity: Double       // 0.03 (0.02...0.05)
    public var ttsRate: Double            // 1.0 (0.6...1.4)
    public var voiceId: String?           // AVSpeechSynthesisVoice.identifier
    public var onboarded: Bool            // false
    public init()
    public var theme: Theme { get }
    public mutating func sanitize()       // clamps everything into range
    public static func load(_ defaults: UserDefaults = .standard) -> ReaderSettings
    public func save(_ defaults: UserDefaults = .standard)
}
public struct Preset: Identifiable { public let id, name, blurb: String; public func applied(to s: ReaderSettings) -> ReaderSettings
    public static let all: [Preset] }      // balanced, light (Light-sensitive), narrow (Narrow focus)

public struct Block: Equatable, Sendable { public var heading: Bool; public var start: Int; public var words: [String] }   // start = global index of first word
public struct RenderedText: Sendable {      // a run of words turned into one string for TextKit
    public let string: String               // words joined by " ", blocks separated by "\n"
    public let firstWord: Int               // global index of the first word included
    public let wordRanges: [Range<Int>]     // UTF-16 offsets per word, index 0 = firstWord
    public let headingWords: Set<Int>       // global indices of words that belong to headings
    public let blockStartWords: [Int]       // global indices where a new paragraph begins
}
public enum TextModel {
    public static func blocks(from raw: String, markdown: Bool) -> [Block]      // soft wraps joined, ## headings, strips light markdown
    public static func wordCount(_ blocks: [Block]) -> Int
    public static func title(from raw: String, filename: String?) -> String
    public static func render(_ blocks: [Block], words: Range<Int>) -> RenderedText   // clamps range; may start mid-paragraph
    public static func windowSize: Int                                              // 2500 words rendered at once
}

public struct Document: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID, title: String, text: String
    public var isMarkdown: Bool
    public var wordCount: Int
    public var position: Int                // global index of first word of the page last read
    public var created: Date, updated: Date
    public init(title: String, text: String, isMarkdown: Bool = false)   // computes wordCount
    public var blocks: [Block] { get }
    public var progress: Double { get }     // position / wordCount, 0...1
}
public final class DocumentStore: @unchecked Sendable {   // one JSON file per document
    public init(directory: URL) throws
    public static func defaultStore() throws -> DocumentStore     // Application Support/DyslexiaRead/Library
    public func list() throws -> [Document]                       // newest updated first
    public func load(_ id: UUID) throws -> Document?
    public func save(_ doc: Document) throws
    public func delete(_ id: UUID) throws
}

public enum SpeechPlan {
    public static func offsets(for words: [String]) -> [Int]                   // UTF-16 start offset of each word in words.joined(" ")
    public static func wordIndex(atUTF16 offset: Int, offsets: [Int]) -> Int   // binary search
    public static func estimatedDurations(words: [String], rate: Double) -> [Double]   // seconds per word, for when no boundary callbacks arrive
    public static let fallbackDelay: Double      // 0.7 s without callbacks => start estimating
    public static func avRate(for ttsRate: Double) -> Float                    // maps 0.6...1.4 to AVSpeechUtterance range around the 0.5 default, clamped 0.1...0.65
}

public struct LineBox: Equatable, Sendable { public var top, height: Double; public var firstWord: Int
    public init(top: Double, height: Double, firstWord: Int) }
public struct RulerBox: Equatable, Sendable {
    public enum Kind: String, Sendable { case bar, shade, underline, dim }
    public var kind: Kind; public var top, height: Double; public var color: UInt32; public var alpha: Double; public var behindText: Bool }
public enum Ruler {
    public static func boxes(mode: RulerMode, theme: Theme, lines: [LineBox], active: Int, pageHeight: Double, dim: Double) -> [RulerBox]
    public static func clampedActive(_ active: Int, lineCount: Int) -> Int
}

public struct CalibrationPassage: Identifiable, Equatable, Sendable { public let id: String; public let text: String
    public let question: String; public let options: [String]; public let answerIndex: Int; public var wordCount: Int { get } }
public struct CalibrationTrial: Equatable, Sendable { public let fontId: String; public let passageId: String }
public struct TrialResult: Equatable, Sendable { public let fontId, passageId: String; public let seconds: Double; public let correct: Bool
    public init(fontId: String, passageId: String, seconds: Double, correct: Bool) }
public struct FontScore: Equatable, Sendable { public let fontId: String; public let wpm: Double?; public let correct: Bool }
public enum Calibration {
    public static func plan(fontIds: [String], passages: [CalibrationPassage], seed: UInt64) -> [CalibrationTrial]   // each font once, passages assigned by seeded shuffle so passage and font are not confounded; order shuffled
    public static func wpm(words: Int, seconds: Double) -> Double
    public static func rank(_ results: [TrialResult], passages: [CalibrationPassage]) -> [FontScore]   // correct answers only, fastest first, incorrect last with wpm nil
    public static let caveat: String      // honest note: one passage per font is noisy, run again to confirm
}

public enum Samples { public static let all: [(title: String, text: String, isMarkdown: Bool)] }   // from Content/Samples.swift
public enum CalibrationContent { public static let passages: [CalibrationPassage] }              // from Content/CalibrationPassages.swift, at least 6
```

## App-side contracts (SwiftUI, iOS 17+)
```swift
// DyslexiaRead/App  (agent "shell")
@main struct DyslexiaReadApp: App                       // owns AppModel, disables animations
@Observable final class AppModel {                      // @MainActor
    var settings: ReaderSettings { didSet { settings.sanitize(); settings.save() } }
    var route: Route
    enum Route: Equatable { case onboarding, library, paste, reader(UUID), settings, calibration }
    func go(_ r: Route)
}
struct RootView: View                                   // instant switch over Route; paints theme bg; preferredColorScheme
extension Color { init(hex: UInt32) }   extension UIColor { convenience init(hex: UInt32, alpha: CGFloat = 1) }
struct ThemedButtonStyle: ButtonStyle                   // 44pt min, theme.accent fill, no pressed animation
struct GrainOverlay: View                               // static, non-interactive, honours settings.grain / grainOpacity

// DyslexiaRead/Library (agent "shell")
struct LibraryView: View            // list of Documents, add (paste / import .txt .md / sample), delete, open -> route .reader(id)
@Observable final class LibraryModel   // wraps DocumentStore; seeds Samples on first launch

// DyslexiaRead/Reader (agent "reader")
struct ReaderView: View {
    init(documentID: UUID, model: AppModel, library: LibraryModel)
}                                    // paged TextKit reader, ruler, TTS bar, margin guide, grain. Writes Document.position.

// DyslexiaRead/Settings (agent "settingsui")
struct SettingsView: View { init(model: AppModel) }       // presets, theme, font, size, cpl (shows measured), spacing, line height, ruler, lab
struct CalibrationView: View { init(model: AppModel) }    // "Find my fastest font"
```
`SettingsView` and `CalibrationView` both end with a Done button that calls `model.go(.library)`
or returns to the reader if opened from one (`model.returnRoute`, an optional `Route` the shell adds and
sets whenever it navigates to settings/calibration from the reader).

## Reader technical plan (agent "reader")
- TextKit 1 paging: `NSTextStorage` + `NSLayoutManager` + a chain of `NSTextContainer`s sized to one page
  (`lineFragmentPadding = 0`). Page text view is a non-scrolling, non-editable `UITextView`; only the current
  page is shown. No scroll view anywhere.
- Windowing: render at most `TextModel.windowSize` (2500) words at once from `TextModel.render`. Window start is
  always the first word of a page. Moving past the last page of a window re-renders from the next page's first
  word; moving back from page 0 renders the preceding window and lands on its last page.
- Column width = `cpl * averageCharWidth` where the average is measured from the real attributed sample at the
  chosen font, size and kerning, clamped to the available width. Surface the measured cpl to Settings through
  `ReaderMetrics` (a small struct the reader owns and `SettingsView` can compute independently with the same
  `ReaderTypesetter` helper the reader agent writes in `DyslexiaRead/Reader/ReaderTypesetter.swift`; settings
  agent may call it).
- Attributes: kerning = `letterEm * size`; extra kerning on space characters = `Typo.wordSpacingEm * size`;
  paragraph line height multiple = `lineHeight`; paragraph spacing about 0.8 line; headings use the bold font.
- Ruler lines come from `layoutManager.enumerateLineFragments(forGlyphRange:)` mapped to word indices with
  `RenderedText.wordRanges`. Overlays are SwiftUI views above/below the text view, `allowsHitTesting(false)`.
- Page turn: tap right 70% of the page = next, left 30% = previous; buttons; keyboard (Right/Space/PageDown,
  Left/PageUp, Down/J ruler down, Up/K ruler up, T toggles speech) via `.keyboardShortcut` or `UIKeyCommand`.
- Speech: `AVSpeechSynthesizer` with delegate `willSpeakRangeOfSpeechString`. One utterance per page.
  Highlight the spoken word with `Theme.speak` as a steady background (no flashing). If no callbacks arrive
  within `SpeechPlan.fallbackDelay`, drive the highlight from `SpeechPlan.estimatedDurations` with a timer.
  At utterance end, if still playing, turn the page (instant) and speak the next. Audio session: `.playback`,
  mode `.spokenAudio`.
- Persist `Document.position` (first word of current page) on every page change and on background.
