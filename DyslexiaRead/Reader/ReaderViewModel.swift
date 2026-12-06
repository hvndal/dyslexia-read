// ReaderViewModel.swift
// State of the paged reader: the document, the window that is typeset (at most TextModel.windowSize words),
// the page and ruler line on show, speech, and persistence of the reading position.
//
// The decisions (what a page or line step does, which words a page owns, which text to speak) are made by
// the pure types in ReaderLogic.swift, PageMath.swift and WordCardLogic.swift. This class applies them and talks to
// TextKit, the library and the speakers. Page changes are instant: state is swapped, nothing is animated.
//
// Round 3 (CONTRACT-R3): the view hands in the settings as drawn (`settings.effective()`, so the Comfort filter's
// line height is already in them). The line height the page is typeset with is worked out here, once, because this is
// the only place that knows the document's language: `ReaderLineHeight.drawn` raises it to the floor the language's
// accents need. The layout is keyed on that final number, so the window is only typeset again when it really changes.
// Press and hold on a word opens the Word card (`openWordCard`), which pauses listening first and never changes the
// page or the ruler.
//
// App-target code: written for the iOS 17 SDK, unverified until macOS CI.

import Foundation
import Observation
import UIKit
import AVFoundation
import DRCore

/// The page on show, ready for `PageTextView`.
struct PageDisplay {
    /// Changes for every page shown (and every re-typeset). ReaderView uses it as the identity of the page's
    /// text view, so each page gets a text view of its own.
    let id: Int
    /// The typeset window the page belongs to. Keeps the text storage alive while the page is on show.
    let window: TypesetWindow
    let pageIndex: Int
    /// The page's text for VoiceOver.
    let accessibilityText: String
}

@MainActor
@Observable
final class ReaderViewModel {

    // MARK: What the views read

    private(set) var isLoaded = false
    /// The document is gone (deleted, or the id is wrong).
    private(set) var isMissing = false
    private(set) var title = ""
    /// The page on show. nil for an empty document or before the first layout.
    private(set) var display: PageDisplay?
    /// Ruler bands of the page on show, in page coordinates.
    private(set) var lines: [LineBox] = []
    private(set) var cursor = ReaderCursor.empty
    /// Share of the text that ends on or before this page, 0...100.
    private(set) var percent = 0
    private(set) var columnWidth: CGFloat = 0
    private(set) var pageHeight: CGFloat = 0
    /// True while the speaker is reading (Listen mode).
    private(set) var isListening = false
    /// Boxes behind the word being spoken, in page coordinates. Empty when nothing is spoken.
    private(set) var markerRects: [CGRect] = []
    /// The calm "Eyes tired? Listen instead." note is on show (once per visit, never while listening).
    private(set) var showTiredNudge = false
    /// The sleep timer stopped the voice: a quiet note says so until the reader acts.
    private(set) var sleepEnded = false
    /// The sleep timer in minutes (0 = off): the Settings default until the reader changes it here.
    private(set) var sleepMinutes = 0
    /// Whole minutes left on the sleep timer while listening, nil when it is off. Changes at most once a minute.
    private(set) var sleepMinutesLeft: Int?
    /// The Word card on show (a word the person pressed and held), nil when closed.
    private(set) var wordCard: WordCardState?
    /// The one-time "Press and hold a word to hear it" hint is on show.
    private(set) var showWordHint = false

    /// What the strip above the bottom bar shows.
    var stripContent: ListenStrip.Content {
        ListenStrip.content(listening: isListening, sleepEnded: sleepEnded, tiredNudge: showTiredNudge,
                            wordCard: wordCard != nil, wordHint: showWordHint)
    }

    /// The ruler line on show, always inside the page.
    var activeLine: Int { Ruler.clampedActive(cursor.activeLine, lineCount: lines.count) }

    /// True once the document is laid out but has no page to show (it holds no words).
    private(set) var isEmpty = false

    // MARK: Private state

    private let documentID: UUID
    private let library: LibraryModel
    private let defaults: UserDefaults
    @ObservationIgnored private var blocks: [Block] = []
    @ObservationIgnored private var totalWords = 0
    @ObservationIgnored private var startPosition = 0
    @ObservationIgnored private var documentLanguage: String?
    @ObservationIgnored private var window: TypesetWindow?
    @ObservationIgnored private var layout: LayoutInputs?
    @ObservationIgnored private var pageSerial = 0

    @ObservationIgnored private var speaker: Speaker?
    @ObservationIgnored private var speechRate = 1.0
    @ObservationIgnored private var speechVoiceId: String?
    @ObservationIgnored private var currentRun: SpokenRun?
    /// Global index of the word last spoken: where Listen resumes after a pause.
    @ObservationIgnored private var spokenWord: Int?
    /// Says the word on the Word card. Made on first use.
    @ObservationIgnored private var wordSpeaker: WordSpeaker?
    /// The reader opened with "listen now": start listening as soon as the first page is on show.
    @ObservationIgnored private var listenWhenReady = false
    /// The hint was offered in this visit (it is offered at most once, and never again after that on this phone).
    @ObservationIgnored private var wordHintOffered = false
    /// Pages turned since the hint appeared. After a few the person has seen the strip, and it goes quiet.
    @ObservationIgnored private var pageTurnsSinceHint = 0

    // Listening extras: timers, lock screen, interruptions.
    @ObservationIgnored private var timers = ListeningTimers(tiredNudgeMinutes: 0, sleepTimerMinutes: 0)
    @ObservationIgnored private var tickTask: Task<Void, Never>?
    @ObservationIgnored private var tiredMinutes = 0
    @ObservationIgnored private var defaultSleepMinutes = 0
    /// The sleep timer chosen in the listening bar. nil = use the Settings default.
    @ObservationIgnored private var sleepChoice: Int?
    @ObservationIgnored private var nudgeShown = false
    @ObservationIgnored private var isForeground = true
    @ObservationIgnored private var nowPlaying: NowPlayingController?
    @ObservationIgnored private var audioObservers: [NSObjectProtocol] = []
    /// A phone call or Siri stopped the voice while listening: carry on when the system says to.
    @ObservationIgnored private var resumeAfterInterruption = false
    private static let tickSeconds: UInt64 = 10
    /// The one-time hint goes away by itself after this many page turns.
    private static let hintPageTurns = 3

    /// What a layout depends on. A change re-typesets and keeps the first word of the page on show.
    /// `style` holds the line height as it is really drawn (comfort extra and language floor included), and
    /// `textColor` is the ink baked into the text (the Comfort filter never changes it).
    private struct LayoutInputs: Equatable {
        var style: ReaderStyle
        var textColor: UInt32
        var cpl: Int
        var available: CGSize
    }

    private enum Landing { case firstPage, lastPage }

    init(documentID: UUID, library: LibraryModel, defaults: UserDefaults = .standard) {
        self.documentID = documentID
        self.library = library
        self.defaults = defaults
    }

    // MARK: Loading and layout

    /// Reads the document from the library. Safe to call again.
    func load() {
        guard !isLoaded, !isMissing else { return }
        guard let doc = library.document(documentID) else {
            isMissing = true
            listenWhenReady = false
            return
        }
        title = doc.title
        blocks = doc.blocks
        totalWords = TextModel.wordCount(blocks)
        startPosition = totalWords > 0 ? min(max(0, doc.position), totalWords - 1) : 0
        documentLanguage = DocumentLanguage.detect(in: doc.text)
        isLoaded = true
    }

    /// Lays the text out for these settings and this much room (the size left after the side margins and the
    /// bars). `settings` are the settings as drawn (`effective()`, so the Comfort filter is already in them) and
    /// `textColor` is the ink of the drawn page. Does nothing when neither the layout nor the room changed:
    /// switching the Comfort filter only re-typesets when it changes the line height. Otherwise the window is
    /// typeset again, starting with the first word of the page on show, and listening carries on from the word that
    /// was being spoken.
    func configure(settings: ReaderSettings, textColor: UInt32, available: CGSize) {
        load()
        guard isLoaded, !isMissing else { return }
        guard available.width > 8, available.height > 8 else { return }
        let next = LayoutInputs(style: drawnStyle(settings), textColor: textColor, cpl: settings.cpl, available: available)
        if next == layout, window != nil { return }

        // A new layout while listening (a rotation, or the app going to the background) must not end the
        // listening: the page is typeset again from the word being spoken and the voice carries on from there.
        // While paused, the last word spoken is kept as the resume point: the new first page starts at it, so
        // Listen still carries on from there. The old run's offsets are invalid after re-typesetting.
        let wasListening = isListening && display != nil
        let pausedAt = wasListening ? nil : spokenWord
        let anchor = spokenWord ?? firstWordOnPage ?? startPosition
        layout = next
        if wasListening {
            speaker?.stop()
        } else if pausedAt != nil {
            speaker?.stop()
            // Cleared during the load so showPage draws no marker (paused = no marker); restored below.
            spokenWord = nil
            currentRun = nil
            markerRects = []
        } else {
            stopListening(clearHighlight: true)
        }

        let column = ReaderTypesetter.column(style: next.style, cpl: next.cpl, availableWidth: available.width)
        columnWidth = CGFloat(column.width)
        pageHeight = max(available.height, ReaderTypesetter.minimumPageHeight(style: next.style))
        loadForward(start: anchor)
        if wasListening {
            spokenWord = nil
            speakPage(resumingAt: nil)
        } else if let pausedAt, !isListening {
            spokenWord = pausedAt
        }
    }

    /// The style the page is typeset in: the settings' font, size and letter spacing, and the line height raised to
    /// the floor this document's language needs for its accents (`ReaderLineHeight.drawn`).
    private func drawnStyle(_ settings: ReaderSettings) -> ReaderStyle {
        ReaderStyle(fontId: settings.fontId, sizePt: settings.sizePt, letterEm: settings.letterEm,
                    lineHeight: ReaderLineHeight.drawn(settings.lineHeight, language: documentLanguage))
    }

    /// First word of the page on show (what is saved as the reading position).
    var firstWordOnPage: Int? {
        guard let window, window.pages.indices.contains(cursor.pageIndex) else { return nil }
        return window.pages[cursor.pageIndex].words.lowerBound
    }

    private func loadForward(start: Int) {
        let range = PageMath.forwardWindow(startingAt: start, total: totalWords, windowSize: TextModel.windowSize)
        install(typeset(range, exactEnd: false), landing: .firstPage)
    }

    private func loadBackward(_ range: Range<Int>) {
        install(typeset(range, exactEnd: true), landing: .lastPage)
    }

    private func typeset(_ range: Range<Int>, exactEnd: Bool) -> TypesetWindow {
        let style = layout?.style ?? ReaderStyle(fontId: "atkinson", sizePt: 20, letterEm: 0.05, lineHeight: 1.6)
        let ink = UIColor(hex: layout?.textColor ?? Theme.creamWhite.text)
        return ReaderTypesetter.typeset(blocks: blocks, words: range, total: totalWords, exactEnd: exactEnd,
                                        style: style, textColor: ink,
                                        columnWidth: columnWidth, pageHeight: pageHeight)
    }

    private func install(_ new: TypesetWindow, landing: Landing) {
        window = new
        isEmpty = new.pages.isEmpty
        guard !new.pages.isEmpty else {
            display = nil
            lines = []
            cursor = .empty
            percent = 0
            // Nothing to read, so a "listen now" has nothing to start.
            listenWhenReady = false
            return
        }
        let counts = new.pages.map { $0.lines.count }
        let index = landing == .firstPage ? 0 : new.pages.count - 1
        let active = landing == .firstPage ? 0 : max(0, counts[index] - 1)
        cursor = ReaderCursor(total: totalWords, windowFirstWord: new.firstWord, windowEndWord: new.endWord,
                              lineCounts: counts, pageIndex: index, activeLine: active)
        showPage()
        if listenWhenReady {
            startPendingListening()
        } else {
            offerWordHintOnce()
        }
    }

    // MARK: Listen on open

    /// The reader was opened with "Listen now" (`AppModel.listenOnOpen`): start listening as soon as the first page
    /// is on show. The view clears the model's flag at once, so this is a one-time request. It is dropped when the
    /// document turns out to be missing or empty.
    func listenWhenPageIsReady() {
        guard !isMissing else { return }
        listenWhenReady = true
        // A page may already be on show (the view came back to an existing view model).
        startPendingListening()
    }

    private func startPendingListening() {
        guard listenWhenReady, display != nil else { return }
        listenWhenReady = false
        // From the top of the page on show, not from the ruler: a newly opened text has no place to resume.
        beginListening(fromRuler: false)
    }

    private func showPage() {
        guard let window, window.pages.indices.contains(cursor.pageIndex) else { return }
        let page = window.pages[cursor.pageIndex]
        pageSerial += 1
        display = PageDisplay(id: pageSerial, window: window, pageIndex: cursor.pageIndex,
                              accessibilityText: window.plainText(page: cursor.pageIndex))
        lines = page.lines
        percent = PageMath.percent(endWord: page.words.upperBound, total: totalWords)
        refreshHighlight()
        persist()
        publishNowPlaying()
    }

    // MARK: Turning pages and stepping the ruler

    func nextPage() {
        guard display != nil else { return }
        var moved = cursor
        let outcome = moved.nextPage()
        apply(outcome, to: moved)
    }

    func previousPage() {
        guard display != nil else { return }
        var moved = cursor
        let outcome = moved.previousPage()
        apply(outcome, to: moved)
    }

    /// One ruler step: +1 down, -1 up. Past the last line the page turns forward, before the first it turns back.
    func stepLine(_ delta: Int) {
        guard display != nil else { return }
        var moved = cursor
        let outcome = moved.stepLine(delta)
        apply(outcome, to: moved)
    }

    private func apply(_ outcome: ReaderCursor.Outcome, to moved: ReaderCursor) {
        switch outcome {
        case .stayed:
            break
        case .moved:
            let pageChanged = moved.pageIndex != cursor.pageIndex
            cursor = moved
            if pageChanged {
                showPage()
                pageDidChange()
            } else {
                announceLine()
            }
        case .loadForward(let start):
            loadForward(start: start)
            pageDidChange()
        case .loadBackward(let range):
            loadBackward(range)
            pageDidChange()
        }
    }

    /// After any page change: a reader who is listening hears the new page from its first word, otherwise the
    /// old spoken word is forgotten.
    private func pageDidChange() {
        // The Word card belongs to the page it was opened on.
        closeWordCard()
        if showWordHint {
            pageTurnsSinceHint += 1
            if pageTurnsSinceHint >= Self.hintPageTurns { showWordHint = false }
        }
        if isListening {
            spokenWord = nil
            speakPage(resumingAt: nil)
        } else {
            spokenWord = nil
            currentRun = nil
            markerRects = []
        }
        if UIAccessibility.isVoiceOverRunning {
            UIAccessibility.post(notification: .pageScrolled, argument: String(localized: "\(percent) percent read"))
        }
    }

    // MARK: Line text for VoiceOver

    /// The words of ruler line `index` on the page on show.
    func lineText(at index: Int) -> String? {
        guard let window, window.pages.indices.contains(cursor.pageIndex), lines.indices.contains(index) else { return nil }
        let page = window.pages[cursor.pageIndex]
        let range = ReaderSpeech.lineWords(lines: lines, index: index, pageWords: page.words)
        guard let run = ReaderSpeech.run(rendered: window.rendered, words: range) else { return nil }
        return run.words.joined(separator: " ")
    }

    private func announceLine() {
        guard UIAccessibility.isVoiceOverRunning, let text = lineText(at: activeLine) else { return }
        UIAccessibility.post(notification: .announcement, argument: text)
    }

    // MARK: Speech

    func toggleListening(settings: ReaderSettings) {
        if isListening { pauseListening() } else { startListening(settings: settings) }
    }

    /// Listen from the same spot: the word last spoken, else the first word of the ruler line (when the ruler
    /// is on), else the top of the page.
    func startListening(settings: ReaderSettings) {
        guard display != nil else { return }
        speechRate = settings.ttsRate
        speechVoiceId = settings.voiceId
        beginListening(fromRuler: settings.ruler != .off)
    }

    private func beginListening(fromRuler: Bool) {
        guard display != nil else { return }
        // One voice at a time: a word being said stops, the card closes, the hint has done its job.
        closeWordCard(releaseAudio: false)
        showWordHint = false
        showTiredNudge = false
        sleepEnded = false
        resumeAfterInterruption = false
        installRemoteControls()
        observeAudioSession()
        isListening = true
        var from = spokenWord
        if from == nil, fromRuler { from = rulerLineFirstWord() }
        speakPage(resumingAt: from)
        tick()
        publishNowPlaying()
    }

    /// Stops the voice. The marker goes away, but the place is kept: Listen carries on from the last word spoken.
    /// `forInterruption` is true when the system took the audio: Listen then carries on by itself when allowed.
    func pauseListening(forInterruption: Bool = false) {
        if !forInterruption { resumeAfterInterruption = false }
        speaker?.stop()
        isListening = false
        markerRects = []
        refreshSleepLabel()
        publishNowPlaying()
    }

    /// Stops the voice and forgets the place.
    func stopListening(clearHighlight: Bool) {
        speaker?.stop()
        isListening = false
        if clearHighlight {
            spokenWord = nil
            currentRun = nil
            markerRects = []
        }
        refreshSleepLabel()
        publishNowPlaying()
    }

    /// First word of the ruler line on show.
    private func rulerLineFirstWord() -> Int? {
        guard let window, window.pages.indices.contains(cursor.pageIndex) else { return nil }
        let page = window.pages[cursor.pageIndex]
        let range = ReaderSpeech.lineWords(lines: lines, index: activeLine, pageWords: page.words)
        return range.isEmpty ? nil : range.lowerBound
    }

    // MARK: Skipping (lock screen and headset)

    /// About `seconds` of listening forward (or back, when negative): the page that starts at that word is shown.
    func skip(seconds: Double) {
        guard display != nil, layout != nil, totalWords > 0 else { return }
        let here = spokenWord ?? firstWordOnPage ?? 0
        let target = ListenProgress.skipTarget(from: here, seconds: seconds, speed: speechRate, totalWords: totalWords)
        loadForward(start: target)
        pageDidChange()
    }

    // MARK: Timers: sleep timer and tired nudge

    /// Call on appear and whenever the two Settings values (or the speed or voice) change.
    func applyListeningSettings(_ settings: ReaderSettings) {
        tiredMinutes = settings.tiredNudgeMinutes
        defaultSleepMinutes = settings.sleepTimerMinutes
        speechRate = settings.ttsRate
        speechVoiceId = settings.voiceId
        pushTimerSettings()
        startTicking()
    }

    /// The reader says whether the app is on screen. A reading stretch only counts while it is.
    func setForeground(_ active: Bool) {
        isForeground = active
    }

    private var effectiveSleepMinutes: Int { sleepChoice ?? defaultSleepMinutes }

    private func pushTimerSettings() {
        timers.configure(tiredNudgeMinutes: tiredMinutes, sleepTimerMinutes: effectiveSleepMinutes)
        if sleepMinutes != effectiveSleepMinutes { sleepMinutes = effectiveSleepMinutes }
        if tiredMinutes == 0, showTiredNudge { showTiredNudge = false }
    }

    /// The "Sleep in N min" button: steps through off, 10, 15, 30, 45, 60 and back to off. The count starts
    /// again from the moment it is changed.
    func cycleSleepTimer() {
        sleepChoice = SleepTimer.next(after: effectiveSleepMinutes)
        pushTimerSettings()
        tick()
    }

    func dismissTiredNudge() {
        showTiredNudge = false
    }

    func dismissSleepNote() {
        sleepEnded = false
    }

    private func startTicking() {
        guard tickTask == nil else { return }
        tickTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.tick()
                try? await Task.sleep(nanoseconds: Self.tickSeconds * 1_000_000_000)
            }
        }
    }

    private func tick() {
        let reading = isForeground && display != nil && !isListening
        let events = timers.tick(now: Date(), reading: reading, listening: isListening)
        if events.contains(.showTiredNudge), !isListening, !nudgeShown {
            nudgeShown = true
            showTiredNudge = true
        }
        if events.contains(.sleepNow), isListening {
            sleepTimerFired()
        }
        refreshSleepLabel()
    }

    /// The timer ran out: stop the voice (nothing fades), keep the place, say so quietly.
    private func sleepTimerFired() {
        pauseListening()
        sleepEnded = true
        speaker?.shutdown()
    }

    private func refreshSleepLabel() {
        var left: Int?
        if isListening, effectiveSleepMinutes > 0, let seconds = timers.sleepRemaining(now: Date()) {
            left = SleepTimer.minutes(fromRemaining: seconds)
        }
        if left != sleepMinutesLeft { sleepMinutesLeft = left }
    }

    // MARK: Lock screen, headset buttons, interruptions

    private func installRemoteControls() {
        let controller = nowPlaying ?? NowPlayingController()
        nowPlaying = controller
        controller.install(NowPlayingController.Handlers(
            play: { [weak self] in
                guard let self, !self.isListening else { return }
                self.beginListening(fromRuler: false)
            },
            pause: { [weak self] in self?.pauseListening() },
            toggle: { [weak self] in
                guard let self else { return }
                if self.isListening { self.pauseListening() } else { self.beginListening(fromRuler: false) }
            },
            nextPage: { [weak self] in self?.nextPage() },
            previousPage: { [weak self] in self?.previousPage() },
            skip: { [weak self] seconds in self?.skip(seconds: seconds) }))
    }

    private func publishNowPlaying() {
        guard let nowPlaying else { return }
        var word = firstWordOnPage ?? 0
        if let spoken = spokenWord, let window, window.pages.indices.contains(cursor.pageIndex),
           window.pages[cursor.pageIndex].words.contains(spoken) {
            word = spoken
        }
        nowPlaying.update(title: title, word: word, totalWords: totalWords, playing: isListening, speed: speechRate)
    }

    private func observeAudioSession() {
        guard audioObservers.isEmpty else { return }
        let center = NotificationCenter.default
        let session = AVAudioSession.sharedInstance()
        audioObservers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: session,
                                                 queue: .main) { [weak self] note in
            let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? NSNumber)?.uintValue ?? 99
            let options = (note.userInfo?[AVAudioSessionInterruptionOptionKey] as? NSNumber)?.uintValue ?? 0
            MainActor.assumeIsolated { if let self { self.audioInterruption(typeRaw: type, optionsRaw: options) } }
        })
        audioObservers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: session,
                                                 queue: .main) { [weak self] note in
            let reason = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? NSNumber)?.uintValue ?? 99
            MainActor.assumeIsolated { if let self { self.audioRouteChanged(reasonRaw: reason) } }
        })
    }

    private func audioInterruption(typeRaw: UInt, optionsRaw: UInt) {
        switch ListenInterruption.decision(typeRaw: typeRaw, optionsRaw: optionsRaw) {
        case .pause:
            if isListening || resumeAfterInterruption {
                pauseListening(forInterruption: true)
                resumeAfterInterruption = true
            }
        case .resume:
            if resumeAfterInterruption {
                resumeAfterInterruption = false
                beginListening(fromRuler: false)
            }
        case .ignore:
            break
        }
    }

    /// Headphones unplugged: stop, so the voice never jumps out of the speaker. No automatic resume.
    private func audioRouteChanged(reasonRaw: UInt) {
        guard ListenInterruption.shouldPauseOnRouteChange(reasonRaw: reasonRaw) else { return }
        // The system may already have paused the voice (didPause marks that as an interruption). A lost route
        // is never a reason to carry on by itself later, so forget any pending automatic resume.
        resumeAfterInterruption = false
        if isListening { pauseListening() }
    }

    /// Speaks the page on show, from `word` when it is on this page, otherwise from the page's first word.
    private func speakPage(resumingAt word: Int?) {
        guard let window, window.pages.indices.contains(cursor.pageIndex) else {
            stopListening(clearHighlight: true)
            return
        }
        let page = window.pages[cursor.pageIndex]
        var from = page.words.lowerBound
        if let word, page.words.contains(word) { from = word }
        guard let run = ReaderSpeech.run(rendered: window.rendered, words: from..<page.words.upperBound) else {
            // Nothing to say on this page (it holds no whole word): go on to the next one.
            speechFinished()
            return
        }
        currentRun = run
        spokenWord = run.firstWord
        refreshHighlight()
        let voice = speaker ?? makeSpeaker()
        voice.start(Speaker.Request(text: run.text, words: run.words, wordOffsets: run.wordOffsets,
                                    rate: speechRate, voiceId: speechVoiceId, languageCode: documentLanguage))
    }

    private func makeSpeaker() -> Speaker {
        let made = Speaker()
        made.onWord = { [weak self] index in self?.speakerReachedWord(index) }
        made.onFinish = { [weak self] in self?.speechFinished() }
        made.onInterrupted = { [weak self] in self?.speechWasInterrupted() }
        speaker = made
        return made
    }

    private func speakerReachedWord(_ index: Int) {
        guard isListening, let run = currentRun, run.words.indices.contains(index) else { return }
        spokenWord = run.firstWord + index
        refreshHighlight()
    }

    /// The page was read to its end. While still listening, turn the page (instantly) and read the next one.
    private func speechFinished() {
        guard isListening else { return }
        if cursor.hasNextPage {
            nextPage()
        } else {
            stopListening(clearHighlight: true)
        }
    }

    private func speechWasInterrupted() {
        // The system took the audio (call, Siri, another app). Remember it, so Listen can carry on afterwards.
        if isListening { resumeAfterInterruption = true }
        isListening = false
        markerRects = []
        refreshSleepLabel()
        publishNowPlaying()
    }

    private func refreshHighlight() {
        guard let window, window.pages.indices.contains(cursor.pageIndex), let word = spokenWord else {
            markerRects = []
            return
        }
        markerRects = window.markerRects(word: word, page: cursor.pageIndex)
    }

    // MARK: Word card (press and hold a word, CONTRACT-R3 section 4)

    /// A press and hold began at `point` of the page area, which is `areaSize` big. `topInset` is the space above the
    /// page's first line inside the area. A press that is not on a word does nothing.
    func pressWord(atAreaPoint point: CGPoint, areaSize: CGSize, topInset: CGFloat) {
        guard let window, window.pages.indices.contains(cursor.pageIndex) else { return }
        let inColumn = WordHit.columnPoint(areaPoint: point, areaWidth: Double(areaSize.width),
                                           columnWidth: Double(columnWidth), topInset: Double(topInset))
        guard let word = window.word(atColumnPoint: inColumn, page: cursor.pageIndex) else { return }
        openWordCard(word: word)
    }

    /// VoiceOver's "Hear word at line": the first word of the ruler line, and each time again the next word of that
    /// line, wrapping round at its end. (VoiceOver has no pointer to press with, so this walks the line.)
    func hearWordAtLine() {
        guard let window, window.pages.indices.contains(cursor.pageIndex) else { return }
        let page = window.pages[cursor.pageIndex]
        let range = ReaderSpeech.lineWords(lines: lines, index: activeLine, pageWords: page.words)
        guard !range.isEmpty else { return }
        var word = range.lowerBound
        if let open = wordCard?.word, range.contains(open), open + 1 < range.upperBound { word = open + 1 }
        openWordCard(word: word)
    }

    /// Opens the card for global word `word` of the page on show, stops page listening first (its place is kept, so
    /// Listen carries on from the same word), and says the word once. The page and the ruler stay as they are.
    func openWordCard(word: Int) {
        guard let window, window.pages.indices.contains(cursor.pageIndex),
              window.pages[cursor.pageIndex].words.contains(word),
              let token = window.token(forWord: word) else { return }
        let language = documentLanguage
        guard let content = WordCardLogic.content(token: token, breaks: { WordSyllables.breaks(in: $0, language: language) })
        else { return }
        if isListening { pauseListening() }
        showWordHint = false
        wordCard = WordCardState(word: word, content: content)
        sayWord()
    }

    /// "Say it again".
    func sayWordAgain() {
        sayWord()
    }

    /// Closes the card and silences the word. Does nothing when it is not open. `releaseAudio` is false when the
    /// page voice is about to take the audio session over itself.
    func closeWordCard(releaseAudio: Bool = true) {
        guard wordCard != nil else { return }
        wordSpeaker?.stop()
        wordCard = nil
        if releaseAudio { releaseAudioAfterWord() }
    }

    /// The person is done with the one-time hint ("Got it").
    func dismissWordHint() {
        showWordHint = false
    }

    private func sayWord() {
        guard let card = wordCard else { return }
        let voice = wordSpeaker ?? makeWordSpeaker()
        voice.speak(card.content.spoken, rate: speechRate, voiceId: speechVoiceId, languageCode: documentLanguage)
    }

    private func makeWordSpeaker() -> WordSpeaker {
        let made = WordSpeaker()
        made.onFinish = { [weak self] in self?.releaseAudioAfterWord() }
        wordSpeaker = made
        return made
    }

    /// The word was said or the card was closed. When nothing else is using the audio session (no listening, no lock
    /// screen controls), give it back, so music or a podcast the person had playing can carry on.
    private func releaseAudioAfterWord() {
        guard !isListening, nowPlaying == nil else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// The first page of a visit offers the hint, once ever on this phone: it is marked as shown the moment it is
    /// offered, so it never comes back.
    private func offerWordHintOnce() {
        // Not while a voice is reading: the listening bar would hide it, and it would be used up unseen.
        guard !wordHintOffered, display != nil, !isListening else { return }
        wordHintOffered = true
        guard WordHint.shouldShow(defaults) else { return }
        WordHint.markShown(defaults)
        showWordHint = true
    }

    // MARK: Persistence and leaving

    /// Saves the first word of the page on show. Cheap: the library ignores an unchanged position.
    func persist() {
        guard let first = firstWordOnPage else { return }
        library.setPosition(documentID, position: first)
    }

    /// Leaving the reader: save the place, silence the voice, give the audio session back.
    func teardown() {
        persist()
        tickTask?.cancel()
        tickTask = nil
        timers.reset()
        for token in audioObservers { NotificationCenter.default.removeObserver(token) }
        audioObservers = []
        resumeAfterInterruption = false
        nowPlaying?.remove()
        nowPlaying = nil
        showTiredNudge = false
        sleepEnded = false
        sleepMinutesLeft = nil
        isListening = false
        spokenWord = nil
        currentRun = nil
        markerRects = []
        listenWhenReady = false
        wordCard = nil
        showWordHint = false
        speaker?.shutdown()
        speaker = nil
        wordSpeaker?.shutdown()
        wordSpeaker = nil
    }
}
