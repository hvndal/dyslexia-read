# The reader

One view model, two surfaces. Everything a person can do works the same in Pages and in Scroll.

| File in `DyslexiaRead/Reader` | What it does |
|---|---|
| `ReaderView` | The screen: bars, the page, cards, quick settings, end card |
| `ReaderParts`, `WordCard`, `QuickSettings`, `FindPlaceView` | What lies around and over the page |
| `ReaderControls` | Shared by them: actions, pressed look, keys, dimmer |
| `ReaderViewModel` | The place (a word number), guide, voice, sleep timer, study session, reminders |
| `ReadingSurface` | What the view model asks of a page: which words are on show, show this word, how |
| `PagedSurface`, `PagedReader` | Pages. The same page breaks as in 1.1 |
| `ScrollSurface`, `ScrollStrip`, `ScrollTileView` | Scroll. The text is drawn in tiles, only a few at a time |
| `ReaderTypesetter`, `PageMath`, `PageTouch` | Laying out words, lines and touches (TextKit 1) |
| `ReaderRules`, `ReaderFeatures`, `VoicePlan` | Small decisions without UIKit |
| `ReaderMemory` | Keeps the last text ready, and guide, pause and sleep timer while Settings or Find place is open |
| `PictureStore`, `PictureRoom` | Pictures: loaded beside the main thread, sized before the text is laid out |

Rules that must stay true:
1. The saved place is the first word on show. A new size, look or layout keeps that word at the top.
2. Nothing moves by itself, and the text never moves under a finger. While scrolling by hand the voice does not pull the page back; "Back to the voice" does.
3. The voice says every word once, also across page ends. A voice that does not report words, and the natural voice, stop at the end of the screen.
4. Lines cut by the screen edge are covered while the scroll rests.
5. A break comes after the sentence, unless "Finish the sentence first" is off.

A session tells `StudyModel` with `voiceIsSpeaking`, `sentenceEnded`, `chapterEnded` and `restNow`.
