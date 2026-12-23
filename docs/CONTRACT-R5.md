# Contract, round 5: the redesign (version 1.2)

Everything in `docs/CONTRACT.md`, `docs/CONTRACT-R2.md`, `docs/CONTRACT-R3.md` and `docs/CONTRACT-R4.md` still applies
unless this file says otherwise. Section 1 names every older line that changes.

Design: Figma file `4GRJN3EfcNR9gAP6PwmMRu`, page "Screens", sections 1 to 9. The words on the drawings are the words in the
app unless a line below says something else.

What round 5 adds: free picture books, scrolling beside pages, a cleaner PDF and EPUB import, a study timer with quiet
sounds, settings grouped by topic, a "Try" section, more fonts, a colour for each area, real Liquid Glass where content
passes underneath, a new welcome, and a Plus offer that shows up where it is needed.

---

## 0. People who already use the app lose nothing

These rules come first. A change that breaks one of them is not finished.

1. Never rename or remove a stored key, a file name, a folder, a theme id, a font id or a raw value. Never reset `onboarded`.
2. A saved place is a word number. The word numbers of a text that is already stored never change. `TextModel`'s rules for
   stored texts are frozen.
3. Clean-up, pictures and new text rules apply only while a text is being imported.
4. Every new stored field is optional or has a tolerant default. For `ReaderSettings`, the default for a missing key is
   exactly what 1.1 does. Every new field in `ReadingLook` is optional.
5. New defaults that differ from 1.1 are set only on a fresh install (`AppModel.firstRunSettings`).
6. Free books are a read-only catalogue inside the app. Nothing is added to the library of someone who updates. A copy is made
   only when a person opens a book.
7. Side files (`<UUID>.cover`, `<UUID>.parts`, `<UUID>.pictures/`) are written before the JSON and removed with it. A JSON file
   that cannot be read is never deleted.
8. Nothing that is free in 1.1 becomes paid. Comfort for the eyes and finding a readable font are never sold.
9. `Packages/DRCore/Tests/OldData` holds real data from 0.1.0, 1.0 and 1.1. `OldDataTests` must pass unchanged.

---

## 1. Older rules that change

| Older line | Now |
|---|---|
| CONTRACT.md 42-50, 237-259: no scroll view in the reader, no pan | The reader has two layouts, **Pages** (the default) and **Scroll**. In Scroll the person moves the text with a finger. Nothing ever scrolls by itself: when the voice or a line step leaves the screen, the text jumps once, without gliding. The ruler still never follows a finger. |
| CONTRACT.md 59-60: "Next page" action | In Scroll, "Next page" and "Previous page" move by one screen. |
| CONTRACT.md 252-259: tap zones turn the page | Only in Pages. In Scroll a single tap does nothing, a double tap listens from the sentence, press and hold opens the word card. |
| CONTRACT-R2.md 15-28: where glass is allowed | Section 6. |
| CONTRACT-R2.md 44-49, DESIGN.md 58-61: hairlines, one accent, no filled cards | Each area has one colour (section 5). Cards in an area's soft tint group what belongs together. Still no shadows. |
| CONTRACT-R2.md 50-51: "No thumbnails" | The library shows covers, and cloth covers for texts without a picture. |
| CONTRACT-R4.md 26: rest reminder "at a page turn" | In Scroll: when the text comes to rest and a sentence starts at the top. |
| CONTRACT-R4.md 35: comfort filter, font test and rest reminder are Plus | They are free since 1.1. The code is right. |
| CONTRACT.md 56, CONTRACT-R3.md 89-90: network use | Three uses, each only after a tap: fetching a link, downloading the natural voice, and the App Store purchase. |

Still true: zero motion, no system Toggle, Picker, Stepper or Form, targets of at least 44 pt, colours only from `Theme`, a word
beside every symbol, a chosen state shown by a word or a check mark and never by colour alone, no medical claims, no streaks,
no scores.

---

## 2. Core (`Packages/DRCore`)

Foundation only. Every public type has tests that run on Linux. No `Date()` inside logic: the caller passes `now`.

### 2.1 Text (`TextModel.swift`, `Chapters.swift`, `TextSearch.swift`)

```swift
public struct Block {
    public var heading: Bool
    public var level: Int            // 1...6 for a heading, 0 otherwise. New, default argument, never changes words.
    public var start: Int
    public var words: [String]
    public var isPicture: Bool       // words == [TextModel.pictureWord]
}
extension TextModel {
    /// A picture is a paragraph that holds only this character. It counts as one word, so windows and places need no
    /// special case. Importers remove stray ones.
    public static let pictureWord = "\u{FFFC}"
    /// Global word numbers of the pictures, in order. The nth one shows `Document.pictures[n]`.
    public static func pictureWords(_ blocks: [Block]) -> [Int]
    /// Words without the pictures: for "1,671 words" and reading times.
    public static func readableWordCount(_ blocks: [Block]) -> Int
}

public struct Chapter: Equatable, Sendable, Identifiable {
    public var index: Int            // also the id
    public var title: String
    public var words: Range<Int>     // from its heading to the next chapter (or the end)
}
public enum Chapters {
    /// Empty when there are fewer than two usable headings. Uses the highest level that appears at least twice. Headings that
    /// follow each other with no text between become one title ("Chapter 1. The Cyclone"). More than 50 words before the first
    /// heading become a chapter titled "" (the app shows "Beginning").
    public static func list(_ blocks: [Block]) -> [Chapter]
    public static func current(_ chapters: [Chapter], at word: Int) -> Chapter?
}

/// The whole text by global word number, without a window (r5/tmp/map-reader/proposal/ReadingText.swift).
public final class ReadingText {
    public init(blocks: [Block], pictures: [DocumentPicture] = [])
    public let blocks: [Block], total: Int
    public func blockIndex(of word: Int) -> Int?; public func token(_ word: Int) -> String?; public func tokens(_ words: Range<Int>) -> [String]
    public func sentence(at word: Int) -> Range<Int>?; public func startsSentence(_ word: Int) -> Bool
    /// Whole sentences, about `target` words: one thing to say aloud. Never cut inside a sentence.
    public func utterance(from word: Int, target: Int = 350) -> Range<Int>
    public func isPicture(_ word: Int) -> Bool; public func picture(_ word: Int) -> DocumentPicture?
}
/// What the rest of the app does with a picture word: skipped by the recap and by One word, said as its description
/// (r5/tmp/map-reader/pics/PictureText.swift).
public enum PictureText { ... }

public struct FoundWord: Equatable, Sendable, Identifiable { public var word: Int; public var before: String; public var match: String; public var after: String }
public enum TextSearch {
    /// Ignores case and accents, finds a phrase across words, whole text, in order, at most `limit`.
    public static func find(_ query: String, in blocks: [Block], limit: Int = 200) -> [FoundWord]
}
```

### 2.2 Documents (`Document.swift`, `DocumentStore.swift`)

New optional fields, read tolerantly, written only when set: `catalogID: String?`, `pictures: [DocumentPicture]?`,
`savedPlaces: [SavedPlace]?`, `finished: Bool?`, `segmentation: Int?` (2.12).

```swift
public struct DocumentPicture: Codable, Equatable, Sendable { public var file: String; public var width: Int; public var height: Int; public var alt: String; public var caption: String? }
public struct SavedPlace: Codable, Equatable, Sendable, Identifiable { public var id: UUID; public var word: Int; public var created: Date; public var snippet: String }
```

`progress` is 1 when `finished == true`. `DocumentStore` gains `picturesDirectory(_ id: UUID) -> URL`,
`savePicture(_ data: Data, named: String, for id: UUID) throws`, `picture(named: String, for id: UUID) -> Data?`,
`saveParts(_: Data, for: UUID) throws`, `parts(for: UUID) -> Data?` (the encoded `ImportCleanup`; `ImportCleanup.swift` has the
typed pair), `unreadableCount: Int` (files that look
like documents but cannot be read), `list()` that does not stop at one bad file, and `delete` removes all side files. Picture names are checked: letters, digits, `-`, `_`,
`.`; no path parts.

### 2.3 Import clean-up (`ImportCleanup.swift`, `PDFTextCleaner.swift`, `EPUBImporter.swift`, `BookStructure.swift`)

```swift
public enum LeftOutReason: String, Codable, CaseIterable, Sendable {
    case pageFurniture      // running heads and feet, page numbers, download stamps
    case blankPages
    case titlePage
    case copyrightPage      // year, publisher, ISBN, edition, printing numbers
    case contents           // the list of contents (it becomes the chapter list)
    case footnotes
    case citationMarks      // [12], only when a numbered reference list was found
    case references
    case index
    case publisherPages     // "Also by", adverts, order forms
    case licence            // Project Gutenberg's header and licence and similar
}
public struct ImportPart: Codable, Equatable, Sendable {
    public var text: String              // whole paragraphs separated by blank lines, or a piece of one when `joined`
    public var reason: LeftOutReason?    // nil: part of the text
    public var joined: Bool              // continues the paragraph before it
}
public struct LeftOutSummary: Equatable, Sendable, Identifiable { public var reason: LeftOutReason; public var pieces: Int; public var words: Int; public var sample: String }
public struct ImportCleanup: Codable, Equatable, Sendable {
    public var parts: [ImportPart]
    public var putBack: Set<LeftOutReason>
    public var summary: [LeftOutSummary]            // in reading order of the enum, without empty ones
    public func text() -> String                    // kept parts and those put back
    /// The same place after a change of `putBack`. Never outside the text.
    public func place(_ word: Int, movingTo other: ImportCleanup) -> Int
    public var startsAt: String?                    // first heading or first words, for "Starts at: ..."
}
```

- **When in doubt, keep it.** A page is only left out when at least two signs agree. A copyright word inside a story is not a
  sign. Nothing between the first and the last chapter is ever left out, except page furniture, footnotes and citation marks.
- PDF: `PDFTextCleaner.cleanup(pages: [PDFPageText], outline: [PDFOutlineItem], language: String?) -> ImportCleanup`.
  `PDFPageText { text: String; lineSizes: [Double]? }` (letter size of each line when PDFKit gives it),
  `PDFOutlineItem { title: String; page: Int; level: Int }`. Outline titles and clearly larger lines become `## ` headings.
  Running heads that alternate between left and right pages are found. The old `clean(pages:)` stays, for its tests.
- EPUB: `EPUBImporter.book(from:) throws -> EPUBBook` with `title`, `cleanup: ImportCleanup` and
  `pictures: [EPUBPicture { href: String, alt: String }]`, one per picture paragraph in reading order. h1 becomes `# `, h2 `## `,
  h3 and deeper `### `. Front and back matter is recognised by `epub:type`, landmarks and the shared rules.
  `ImportCleanup.droppingPictures(at: Set<Int>)` removes pictures the app could not use. The old `extract(from:)` stays.
- Plain text and pasted text: only the Project Gutenberg header and licence are recognised, only when both markers are there.
- Titles such as "Contents", "Copyright", "References", "Index", "Also by" are known in all 27 languages of the app
  (`BookStructure.swift`).

### 2.4 Settings (`ReaderSettings.swift`)

| New field | Missing key (people who update) | Fresh install |
|---|---|---|
| `layout: ReadingLayout` (`pages`, `scroll`) | `pages` | `pages`, or what the welcome sets |
| `showPictures: Bool` | true | true |
| `softPictures: Bool` (dim pictures a little on dark pages) | true | true |
| `showTimeLeft: Bool` | false | true |
| `areaColors: AreaColorStrength` (`full`, `soft`, `off`) | full | full |
| `keepAwake: Bool` (screen stays on while reading, for up to 10 minutes without a touch) | false | true |

`listenPictures: Bool` (say the description of a picture aloud) is false for both.

`ReadingLook` is not extended. `Preset.light` sets `glassChrome = false` and `layout = pages`; `SettingsPresetMatch` ignores both,
so nobody loses their "Selected" mark.

### 2.5 Fonts (`ReaderFont.swift`)

Done, in `ReaderFont.swift`, `Typo.swift`, `LanguageLetters.swift` and `DyslexiaRead/Reader/ReaderFace.swift` (the one place that turns
a font into a `UIFont` or `Font`). 14 fonts in 6 groups:

| Group (words on screen) | Fonts |
|---|---|
| Plain | Atkinson Hyperlegible, Inclusive Sans, Luciole, Device default |
| Wide and open | Lexend, Verdana |
| Bookish | Literata, New York, Georgia, Aleo |
| Heavy bottom | OpenDyslexic |
| Friendly | Rounded, Comic Relief |
| Typewriter | Courier Prime |

The four fonts of 1.1 draw exactly as before. A font that lacks letters of the app's language is not listed; the font in use always
is. Under the list: "No font has been shown to fix dyslexia. Choose the one that feels easiest. You can change it at any time."
OpenDyslexic's line: "Heavy bottoms and wide gaps. Some people like it." Never "dyslexia font". The speed test keeps four fonts
(`ReaderFont.speedTestIds`). A page "Font licenses" shows every credit and licence text.

### 2.6 Area colours (`AppArea.swift`)

`public enum AppArea: String, CaseIterable, Sendable { case read, library, listen, study, comfort, tryout }`

```swift
extension Theme {
    public func areaInk(_ area: AppArea, _ strength: AreaColorStrength = .full) -> UInt32   // words, symbols, solid fills
    public func areaTint(_ area: AppArea, _ strength: AreaColorStrength = .full) -> UInt32  // soft card, chosen tab
    public func areaFill(_ area: AppArea, _ strength: AreaColorStrength = .full) -> UInt32  // solid button
    public func onArea(_ area: AppArea, _ strength: AreaColorStrength = .full) -> UInt32    // words on a solid button
    public func muted(on background: UInt32) -> UInt32                                      // small words on a tint
}
```

| Area | Ink, light / dark | Tint, Cream white / Soft dark | Solid fill, dark |
|---|---|---|---|
| read | the theme's own accent | F3E2C9 / 453B2E | 655336 |
| library | 045D69 / 8ACFD6 | D3EAE9 / 173533 | 206065 |
| listen | 425198 / 879FE1 | DDE1F5 / 2D3650 | 4C5676 |
| study | 652152 / C992AB | E5C3CF / 4C3843 | 734C5E |
| comfort | 315E39 / 93B97D | DCEBD6 / 2D3C29 | 435D3A |
| tryout | 8C3B2A / E3AA96 | F8DED3 / 46312B | 744A3E |

Done, in `AppArea.swift`, with tests over 870 pages. Also there: `areaFill` (a solid button: the ink on light pages, a deep tone with a
1.5 pt outline in the ink on dark pages, because a large pale button is the brightest thing on the screen), `onArea` (words on it),
`muted(on:)` (small words on a tint), `areaCover` and `coverText` (cloth covers).

On another page colour, or with the Comfort filter on, the tint moves with the page (each channel times page / reference page).
The ink is mixed toward the text colour in steps of 5% until it reaches 4.5:1 on the page, the surface and its own tint; if that
is impossible it is the text colour. `soft` mixes the tint halfway to the page. `off` gives the theme's accent and surface, which
is the look of 1.1. Tests cover six themes, every Comfort setting, all areas and strengths.

### 2.7 Study (`StudySession.swift`, `StudySettings.swift`, `ReadingPace.swift`)

```swift
public struct StudyPlan: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case short, classic, long, chapter, own }
    public var kind: Kind; public var readMinutes: Int; public var restMinutes: Int; public var rounds: Int
    public static let short, classic, long, chapter: StudyPlan      // 10+3 x2, 25+5 x4, 50+10 x2, to the end of the chapter
}
public struct StudySession: Codable, Equatable, Sendable {
    public enum Phase: String, Codable, Sendable { case reading, finishing, resting, restOver, done }
    public enum Event: Equatable, Sendable { case finishSentence, restStarts, restEnds, sessionEnds }
    public private(set) var plan: StudyPlan, phase: Phase, round: Int, documentID: UUID?, isPaused: Bool
    public init(plan: StudyPlan, documentID: UUID?, now: Date)
    public mutating func tick(now: Date) -> [Event]       // safe after hours in the background: never skips past the next rest
    public mutating func pause(now: Date); public mutating func resume(now: Date)
    public mutating func sentenceEnded(now: Date) -> [Event]      // finishing -> resting
    public mutating func chapterEnded(now: Date) -> [Event]       // only for `.chapter`
    public mutating func readOn(now: Date)                         // skip the rest, or start the next round
    public mutating func restNow(now: Date) -> [Event]
    public mutating func stop(now: Date)
    public func secondsLeft(now: Date) -> Int?; public func minutesRead(now: Date) -> Int
}
```

It stores end times, never "seconds left", so a session survives the app being closed. After 60 seconds in `finishing` the rest
starts anyway. A session left alone for more than 3 hours is over.

`StudySettings` (Codable, tolerant, key `lagom.study.v1`): `plan`, `own: StudyPlan` (read 5...60, rest 1...30, rounds 1...8),
`sound: String` (id), `volume` 0.1...1 (0.3), `quieterWhileListening` (true), `finishSentence` (true), `chime` (true), `notify`
(false), `keepAwake` (true), `lastDocumentID`, `active: StudySession?`.

`ReadingPace` (key `lagom.pace.v1`): learns words per minute from page turns and scroll stops, ignores gaps under 2 seconds and
over 5 minutes, 60...400, starts at 150. `minutes(for words: Int) -> Int`, at least 1.

### 2.8 Sounds (`SoundRecipe.swift`)

`SoundRecipe` makes a seamless mono loop as `[Float]` from an id, a sample rate and a seed: `white`, `pink`, `brown`, `green`,
`rain`, `stream`, `waves`, `wind`, `fan`, `train`, `night`, `pulse`. No recordings, no licences. Same loudness (RMS within 1 dB),
peak at most 0.9, no click at the loop point (tested), 20 to 40 seconds long. `chime()` is one soft tone of 1.2 seconds.
`SoundRecipe.isPlus(_ id:)`: white, pink, brown and green are free.

### 2.9 Try (`Compare.swift`)

```swift
public enum CompareTopic: String, CaseIterable, Codable, Sendable { case letters, spacing, pageColor, guide, listening }
public struct CompareRound: Equatable, Sendable { public var text: String; public var firstIsA: Bool }
public struct ComparePlan: Equatable, Sendable { public static func make(texts: [String], rounds: Int = 5, seed: UInt64) -> [CompareRound] }  // each order 2 or 3 times
public enum CompareAnswer: String, Codable, Sendable { case first, second, same }
public struct CompareResult: Codable, Equatable, Sendable { public var topic: CompareTopic; public var a: String; public var b: String; public var forA: Int; public var forB: Int; public var same: Int; public var date: Date
    /// "a" or "b" when it won by at least 2 rounds, otherwise nil: "They felt the same".
    public var winner: String? }
```

`LocalizedContent.compareTexts(for:)` gives five short texts of 2 or 3 sentences in each of the ten languages (English otherwise).
Results are kept in `lagom.try.v1` and never leave the phone. No score, no promise, no claim about how well someone reads.

### 2.10 Scroll plan (`ReadingTiles.swift`)

`ReadingTiles.cut(_ text: ReadingText) -> [Range<Int>]` (whole paragraphs, a tile closes at 350 words, only a paragraph over 2,500
words is cut, at a sentence end), `TileHeights` (estimated and measured heights, `measure(_:at:)` returns the change) and
`ScrollLines.firstWholeLine`. Taken from `r5/tmp/map-reader/proposal/ReadingTiles.swift`, with its checks as tests.

### 2.11 Free books (`PictureBook.swift`)

```swift
public struct PictureBook: Codable, Identifiable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case story, poem, nature, space, places, art }
    public var id: String, title: String, shortTitle: String?, byline: String, kind: Kind, blurb: String, credit: String
    public var language: String, cover: String, text: String, words: Int, pictures: [DocumentPicture], order: Int
}
public struct BookCatalog: Codable, Equatable, Sendable { public var version: Int; public var books: [PictureBook] }
```

`DyslexiaRead/Resources/Books/catalog.json` and one folder per book (`text.txt`, pictures as WebP or JPEG, at most 1600 px and
about 1.5 MB per book). `tools/books/check.py` proves: every picture exists and is used once, the number of picture paragraphs
equals `pictures.count`, no Project Gutenberg name or licence is left, every credit is there, sizes are within limits.

### 2.12 Text rules for other scripts

Russian, Ukrainian, Greek and Korean texts read well already. Japanese, Chinese and Thai have no spaces between words, so 1.1 takes a
whole paragraph for one word. `Document.segmentation: Int?` (nil or 0: the rule of 1.1, every text people already have; 1: the text
holds invisible marks, U+200B, where a word starts without a space). `Segmentation.prepare` sets it once, when a text is added, and
only for a text with at least four letters in a row of such a script. Nothing recomputes it. Four phrase files (170 KB, BudouX,
Apache 2.0) lie in `Resources/Phrases`. Also: old Japanese and Russian text files are read (`LegacyText`), joined letters of Arabic and
Hindi stay together (no letter spacing), right-to-left texts align right. Not in this release: the app itself in those languages.

---

## 3. App shell (`DyslexiaRead/App`)

- `AppModel.Route`: `onboarding, library, study, settings, paste, addText, gallery, book(String), importReport(UUID), reader(UUID),
  findPlace(UUID), calibration, tryHub, compare(CompareTopic), plus`.
- `history: [Route]` is the way back. `go(_:)` remembers the screen it leaves; `back()` returns to it; `openTab(_:)` clears it.
  `backTitle` names where Back goes ("Library", "Settings", "Study", "Back to the page"). `returnRoute` and `closeSubscreen()` go
  away.
- `settingsPage: SettingsPage` lives in the model, so coming back opens the same page.
- Drafts live in the model: `pasteTitle`, `pasteText`.
- The tab bar (`ChromeTabBar`: Library, Study, Settings) is drawn by `RootView` on the three tab screens only, and not when Settings
  was opened from the reader.
- `RootView` also draws, above every screen: the break and "session done" screens, the Plus card, the dimmer (all screens, not only
  the reader).
- `AudioSessionOwner.shared` is the only code that touches `AVAudioSession` activation: `claim(_:)`, `release(_:)` with `pageVoice`,
  `wordVoice`, `settingsSample`, `studySound`. The session is given back when the last claim ends. One owner for "now playing" too.

### 3.1 Lagom Plus: easy to buy, exactly when it is needed

1. Everything that needs Plus carries a small "Plus" tag before it is tapped.
2. A tap on it shows the card over the same screen: what was tapped, four plain benefits, the price on the button, "Not now" and
   "Restore purchase". The person sees or hears the thing where that is possible (a sound plays for 20 seconds).
3. After buying, the app does what was asked for. No second tap. That is also true on the full Plus screen: the pending action is
   kept in `plusAction` until Plus is left with "Not now".
4. A PDF, EPUB or shared file is read first. The offer shows its title and cover, and after buying it opens. "Open in" keeps its
   copy until the offer is answered. A file that cannot be read never leads to an offer.
5. Settings shows Lagom Plus first until it is bought, then last.
6. The library shows one quiet Plus card under the books, never above the person's own texts, and never after buying.
7. No countdowns, no struck-out prices, no second offer after "Not now" in the same place.

`PlusFeature` gains `scan` (scan a page) and `sounds` (Rain, Stream, Waves and the other nature and machine sounds). Free: the timer
with all its plans, the four plain noises, scrolling, every font, free books, chapters, search, saved places, Try. "Plus" in one
sentence: bring in books and pages, and get more to listen to.

### 3.2 First start and updates

- Welcome: five steps as drawn. Step 1 shows a crowded page and "Make it calmer": the same words with room, without motion. Answers are
  kept in memory and applied at the end or at "Skip" (nothing is stored when it is
  closed halfway). The live sample on top changes with each answer. The video is a link in Help.
- Step 5 opens the chosen book, or "Add a text".
- Someone who updates sees one card in the library, "New in Lagom", until "Got it" (`lagom.whatsNew.v1.2`). Fresh installs never
  see it.
- Fresh installs get no sample texts. The localised samples are offered in the gallery as "Short texts" in the person's language.

### 3.3 Interfaces between the parts

Written once, used by everyone. Whoever needs something else asks for it instead of adding a second way.

**`AppModel`** (done, `App/AppModel.swift`): `go(_:)`, `back()`, `openTab(_:)`, `open(_ id:, listening:)`, `openSettings(_ page:)`,
`settingsBack()`, `settingsPage`, `tab`, `history`, `showsTabBar`, `backTitle`, `pasteTitle`, `pasteText`, `pace`, `showsWhatsNew`,
`dismissWhatsNew()`, `showPlus(_:then:)`, `offerPlus(_:then:declined:)`, `openPlusScreen()`, `closePlus()`, `apply(_ preset:)`, `finishOnboarding(with:)`.

**`StudyModel`** (done, `Study/StudyModel.swift`): `settings`, `session`, `minutesLeft`, `overlay`, `heard`, `trying`, `isRunning`,
`isFinishing`, `isPaused`, `chosenSound`, `start(_:documentID:)`, `pause()`, `resume()`, `sentenceEnded()`, `chapterEnded()`, `readOn()`,
`restNow()`, `stop()`, `closeDone()`, `minutesRead`, `choose(_:)`, `tryOut(_:)`, `endTrying()`, `setVolume(_:)`, `voiceIsSpeaking(_:)`.

**`LibraryModel`** (keeps everything it has; new):

```swift
// Free books
var books: [PictureBook] { get }                                   // in shelf order, read once from Resources/Books/catalog.json
func book(_ id: String) -> PictureBook?
func bookCover(_ id: String) -> UIImage?                           // small cache, decoded at the size it is drawn
func openedBook(_ id: String) -> Document?                         // the copy in the library, if it was opened before
func openBook(_ id: String) -> Document?                           // the copy, made on first opening; keeps its place later
var shortTexts: [(title: String, text: String, isMarkdown: Bool)]  // the localised samples, offered in the gallery
func openShortText(_ index: Int) -> Document?
// Pictures in a text
func pictureURL(_ picture: DocumentPicture, of document: Document) -> URL?     // the reader decodes and caches
// Files
var readyFile: ReadyFile? { get }                                  // read, waiting for Lagom Plus: title, cover, pages
func addReadyFile() -> Document?
func dropReadyFile()
var importProgress: ImportProgress? { get }                        // name, page, pages; nil when nothing is read
func cancelImport()
func addScan(_ pages: [String], title: String) -> Document?
// What was left out
func report(_ id: UUID) -> ImportCleanup?                          // nil when nothing was left out
func hasReport(_ id: UUID) -> Bool                                 // something other than page furniture was left out
func setPutBack(_ reasons: Set<LeftOutReason>, for id: UUID)       // changes the text and moves the place with it
// Places
func setPosition(_ id: UUID, position: Int)                        // writes a small file, not the text
func markFinished(_ id: UUID, _ finished: Bool)
func savePlace(_ id: UUID, word: Int, snippet: String)
func removePlace(_ id: UUID, place: UUID)
func rename(_ id: UUID, to title: String)
func startOver(_ id: UUID)                                         // "Mark as not started"
```

`FileOpener.finish` and `FileOpener.show` (done, `App/DyslexiaReadApp.swift`) say what happens after a file was read. Every place
that opens files uses them.

**Views and their files** (one owner each): `LibraryView`, `AddTextView`, `PasteView`, `GalleryView`, `BookView(bookID:)`,
`ImportReportView(documentID:)` in `Library/`; `ReaderView(documentID:model:library:study:)`, `FindPlaceView(documentID:)` in `Reader/`;
`StudyView`, `OwnSessionView`, `ChooseTextView`, `StudyOverlayView(overlay:)` in `Study/`; `SettingsView`, `CalibrationView(model:)` in
`Settings/`; `TryView`, `CompareView(topic:)` in `Try/`; `OnboardingView`, `PlusView`, `PlusPromptCard` in `App/`. Views without
parameters read `AppModel`, `LibraryModel`, `StudyModel`, `PurchaseManager` with `@Environment(...)`.

**`App/Kit.swift`** (done) has every shared part: `ScreenScroll`, `ScreenTitle`, `SectionTitle`, `ScreenNote`, `SmallPrint`, `BackButton`,
`AreaButton`, `AreaButtonStyle`, `AreaCard`, `AreaLink`, `IconTile`, `PlusTag`, `SelectedMark`, `ProgressBar`, `RuledRow`, `LinkRow`,
`OnOffRow`, `StepRow`, `ChoiceRow`, `ChoicePill`, `WrapRow`, `BookCover`, `AreaPaint`, `Painted`. A screen sets its area once with
`.environment(\.drArea, .study)`. The older `ThemedButtonStyle` and `SettingsControls` go away as their screens move over.

---

## 4. Screens

### 4.1 Library (`DyslexiaRead/Library`)

Order: the current book (cover, "Continue reading", "Listen"), your texts, links waiting, free picture books, Try card, Plus card,
privacy line. Your texts are rows: a small cover without words (52 x 68), the title in bold on up to two lines, "35% read", a bar.
Cloth covers get an area colour from the text's id. Free books are large covers. "Edit" shows Rename, Remove, "Mark as not started".
"Add a text": paste (Apple's `PasteButton`, one tap opens the text), choose a file, scan a page (camera, or a photo), web link, free
books. While a large file is read: its name, "Page 40 of 214", "Cancel". No spinner.
"Ready to read" (`importReport`) is shown when something other than page furniture was left out. Its title is the name of the file.
Each row has "Put back", which then reads "Kept" with a check mark; a second tap leaves it out again; "Keep everything" puts all back.
The same page opens later from the book's edit menu ("What was left out"), and the place moves with the text.
Scanning uses VisionKit's document camera and Vision text recognition on the phone. Nothing is sent anywhere, the pictures are
not kept. `NSCameraUsageDescription` is localised. A PDF that is only pictures leads to "Take photos of the pages".

### 4.2 Reader (`DyslexiaRead/Reader`)

The plan is `r5/map-reader.md`, with these choices:

- The view model keeps the text, voice, card, recap, rest, timers and saving. Everything that knows pages, lines or TextKit is
  behind `protocol ReadingSurface`: `PagedSurface` (the code of 1.1, moved, no visible change) and `ScrollSurface`.
- Top: Back, place ("Ch. 3, 24%", in a session "24%, 18 min"; opens `findPlace` or the session chips), "Comfort" with a ring, or a
  check mark and bold when it is on. VoiceOver says On or Off.
- Bottom bar: four places (Previous page, Next page, Listen, Settings), words at 15 pt. "Line up" and "Line down" are two large
  buttons in the strip above the bar while a guide is on. The strip has a fixed height, so the page never moves, and shows one thing
  at a time: word card, listening tools, session tools, a note, "Put it back" after a change of look, or the line buttons.
- Pictures are layers over a line that keeps their room, not attachments: at most 60% of the page high (picture and caption never
  higher than the page), 1.2 times the column in Scroll. The ruler stops on a picture as on a line. A tap on one turns the page; press and hold says its
  description. With `softPictures`, pictures on dark pages and with Comfort on lie under a 30% veil of the page colour. The caption is
  drawn under the picture in the muted colour, inside the room the picture keeps: it is not part of the words.
- Scroll: tiles, slices and the correction in `layoutSubviews` as in the plan. When scrolling stops, a whole line rests at the top
  (`scrollViewWillEndDragging` moves the target to a line). Behind the top and bottom controls lies the solid page colour, so no
  half-hidden lines show. No scroll bar: the percent is at the top. A single tap does nothing.
- While listening in Scroll the text jumps once when the spoken line leaves the screen. If the person scrolls away, the text stays
  and the strip offers "Back to the voice".
- One utterance is whole sentences, about 350 words, in Scroll and in Pages (system voices; the natural voice keeps one page).
- Defects D1 to D12 of the plan are fixed on the way. D13 (each saved place writes the whole text): places go to a small file
  `<UUID>.place` beside the text, read back over `Document.position`; the text is written again only when it changes.
- Changing the layout keeps the word at the top. "Settings" opens the Quick settings panel (page colours with their names, size,
  spacing, guide, Pages or Scroll); "All settings" opens Settings.
- `findPlace`: chapters with minutes ("Finished" for those behind), saved places, find a word, "Save this place".
- At the end: "You finished The Pied Piper.", "Back to the Library", and the shelf says "Finished".

### 4.3 Study (`DyslexiaRead/Study`)

Study, My own session, break, session done, as drawn. Times are words, not a clock: "25 minutes", "4 minutes left", "Less than a
minute", changing once a minute. "Start reading" names the text above it and has "Change". The timer never interrupts a sentence that
is being read aloud. In silence the strip says "Time for a break" and the person taps when ready (with "Finish the sentence first"
on), or the break starts at once (off). While a session runs, its breaks replace the rest reminder and the tired-eyes reminder.
The break has no picture: "Look at something far away. Stand up if you like."
Sounds go on when the screen locks. The voice makes them quieter, never the other way round. Volume starts at 30%.
Wording: "Some people like a steady sound. Others read better in silence." No claim that a sound helps attention.

### 4.4 Settings (`DyslexiaRead/Settings`)

A menu with search, then one short page per topic. The second line of each row shows what is set now ("Cream white, filter off").
Pages: Lagom Plus (first until it is bought, then last), Comfort (six page colours, the Comfort filter's own page, dimmer, grain, Liquid
Glass, colour of the areas), Text (size, spacing of letters, lines and paragraphs, width, Fonts), Reading view (Pages or Scroll,
guide, margin guide, where I left off, pictures, time left, keep the screen on, rest reminder, Labs), Listening (voice, speed,
highlight, Lock Screen, sleep timer), Study and sound (plan, sounds, chime, both reminders), Try, Help and research.
A live sample stays in sight on top of Comfort, Text, Fonts and Reading view. **Every control of 1.1 is still there, once**
(list: `r5/map-library-settings.md` 5.1). Help and research holds the privacy text and link, support link, credits and licences for
fonts, books and voices, and "What the research says".

### 4.5 Try (`DyslexiaRead/Try`)

"Compare two pages and keep the one you like. No score." Cards: Letters, Spacing, Page color, Guide or no guide, Read and listen, My
fastest font. A comparison asks "Which page is easier to read?": the same words twice on the person's own page colour, one difference,
five rounds, mixed order, "No difference" is an answer. The result offers "Use" and "Keep mine". It is not a test of a person.

## 5. Colour

Words and symbols on the page use `areaInk`; a solid button uses `areaInk` with `onArea` on it; a card uses `areaTint` with the text
colour. One area per screen, except menus that lead to several areas. The reading page itself keeps the reader's page colour.

---

## 6. Liquid Glass (`Glass.swift`, `Chrome.swift`, `ChromeLookEnvironment.swift`)

- Glass is on: the tab bar, the reader's top capsules (one group) and bottom bar, the book page's action bar.
- Never on: the reading page, cards, lists, buttons inside scrolling content, or on top of other glass.
- Content passes underneath. Tab bar over the library: page colour at 80% under the glass (words keep at least 5:1 over any cover).
  In the reader the controls lie on the solid page colour: no half-hidden lines.
- Only `Glass.swift` names a glass API, behind `#if compiler(>=6.2)` and `if #available(iOS 26.0, *)`. No `.interactive()`, no
  `.buttonStyle(.glass)`, no glass ids, no unions, `glassEffectTransition(.identity)`, container spacing 0.
- Flat in the theme's colours when Reduce Transparency or Increase Contrast is on, on iOS 17 and 18, or with the switch off.

---

## 7. Words

US English in the code. Every string in 27 languages before a release (`docs/L10N.md`). New counted nouns go into
`tools/l10n/overrides.json`. Names in a `switch` return `LocalizedStringKey("...")`.

## 8. Checks before a push

1. `swift test` in `Packages/DRCore`.
2. `python3 tools/l10n/extract.py --check`, `lint.py`, `violations.py`.
3. The Swift type check for the app target.
4. `tools/books/check.py`.
5. UI tests compile; labels they use exist.
