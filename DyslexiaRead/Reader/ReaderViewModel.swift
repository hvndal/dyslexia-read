// ReaderViewModel.swift
// State of the paged reader: the document, the window that is typeset (at most TextModel.windowSize words),
// the page and ruler line on show, speech, and persistence of the reading position.
//
// The decisions (what a page or line step does, which words a page owns, which text to speak) are made by
// the pure types in ReaderLogic.swift and PageMath.swift. This class applies them and talks to TextKit,
// the library and the speaker. Page changes are instant: state is swapped, nothing is animated.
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

    /// What the strip above the bottom bar shows.
    var stripContent: ListenStrip.Content {
        ListenStrip.content(listening: isListening, sleepEnded: sleepEnded, tiredNudge: showTiredNudge)
    }

    /// The ruler line on show, always inside the page.
    var activeLine: Int { Ruler.clampedActive(cursor.activeLine, lineCount: lines.count) }

    /// True once the document is laid out but has no page to show (it holds no words).
    private(set) var isEmpty = false

    // MARK: Private state

    private let documentID: UUID
    private let library: LibraryModel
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

    /// What a layout depends on. A change re-typesets and keeps the first word of the page on show.
    private struct LayoutInputs: Equatable {
        var style: ReaderStyle
        var themeId: String
        var cpl: Int
        var available: CGSize
    }

    private enum Landing { case firstPage, lastPage }

    init(documentID: UUID, library: LibraryModel) {
        self.documentID = documentID
        self.library = library
    }

    // MARK: Loading and layout

    /// Reads the document from the library. Safe to call again.
    func load() {
        guard !isLoaded, !isMissing else { return }
        guard let doc = library.document(documentID) else {
            isMissing = true
            return
        }
        title = doc.title
        blocks = doc.blocks
        totalWords = TextModel.wordCount(blocks)
        startPosition = totalWords > 0 ? min(max(0, doc.position), totalWords - 1) : 0
        documentLanguage = Speaker.detectLanguage(in: doc.text)
        isLoaded = true
    }

    /// Lays the text out for these settings and this much room (the size left after the side margins and the
    /// bars). Does nothing when neither changed. Otherwise the window is typeset again, starting with the
    /// first word of the page on show, and any speech stops (the text under the voice has moved).
    func configure(settings: ReaderSettings, available: CGSize) {
        load()
        guard isLoaded, !isMissing else { return }
        guard available.width > 8, available.height > 8 else { return }
        let next = LayoutInputs(style: ReaderStyle(settings), themeId: settings.themeId, cpl: settings.cpl, available: available)
        if next == layout, window != nil { return }

        // A new layout while listening (a rotation, or the app going to the background) must not end the
        // listening: the page is typeset again from the word being spoken and the voice carries on from there.
        let wasListening = isListening && display != nil
        let anchor = (wasListening ? spokenWord : nil) ?? firstWordOnPage ?? startPosition
        layout = next
        if wasListening {
            speaker?.stop()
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
        }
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
        let theme = Theme.byId(layout?.themeId ?? "cream")
        return ReaderTypesetter.typeset(blocks: blocks, words: range, total: totalWords, exactEnd: exactEnd,
                                        style: style, textColor: theme.uiText,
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
            return
        }
        let counts = new.pages.map { $0.lines.count }
        let index = landing == .firstPage ? 0 : new.pages.count - 1
        let active = landing == .firstPage ? 0 : max(0, counts[index] - 1)
        cursor = ReaderCursor(total: totalWords, windowFirstWord: new.firstWord, windowEndWord: new.endWord,
                              lineCounts: counts, pageIndex: index, activeLine: active)
        showPage()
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
        speaker?.shutdown()
        speaker = nil
    }
}
