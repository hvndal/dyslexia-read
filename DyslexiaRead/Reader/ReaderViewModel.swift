// ReaderViewModel.swift
// State of the reader: the text, the voice, the notes in the strip, the timers and the saved place.
//
// It knows the text by word numbers only. How the text is laid out, as pages or as one long scroll, is behind
// `ReadingSurface`: this class asks the surface to move and is told which words are on show. The decisions are made by the
// pure types in VoicePlan.swift, ReaderRules.swift, ReaderLogic.swift and WordCardLogic.swift.
//
// The place that is saved is always the first word on show. Three things move the text: the person, the voice, and a new
// layout, which keeps the word at the top. Every one of them ends in `placeChanged(from:)`.
//
// The voice reads whole sentences from the text itself, so a new layout does not touch it. When it reaches a word that is
// not on show, the text follows in one step, unless the person scrolled away from it.
//
// App-target code: written for the iOS 17 SDK, unverified until macOS CI.

import Foundation
import Observation
import UIKit
import AVFoundation
import DRCore

@MainActor
@Observable
final class ReaderViewModel {

    /// The layout on show. Only one is alive, the other one costs no memory.
    enum Shown {
        case pages(PagedSurface)
        case scroll(ScrollSurface)
    }

    // MARK: What the views read

    private(set) var shown = Shown.pages(PagedSurface())
    /// The document is gone (deleted, or the id is wrong).
    private(set) var isMissing = false
    /// The document holds no words.
    private(set) var isEmpty = false
    private(set) var title = ""
    /// Where the person is. nil before the first layout.
    private(set) var place: ReadingPlace?
    /// The number of the chapter on show, nil in a text without chapters.
    private(set) var chapterNumber: Int?
    /// The last word was read: the end card stands in the page's place.
    private(set) var isFinished = false
    /// True while the voice reads the text.
    private(set) var isListening = false
    /// The voice reads something that is not on show, because the person scrolled away from it.
    private(set) var voiceIsAway = false
    private(set) var showTiredNudge = false
    /// The sleep timer stopped the voice.
    private(set) var sleepEnded = false
    /// The sleep timer in minutes (0 = off): the Settings default until it is changed here.
    private(set) var sleepMinutes = 0
    /// Whole minutes left on the sleep timer while listening, nil when it is off. Changes at most once a minute.
    private(set) var sleepMinutesLeft: Int?
    private(set) var wordCard: WordCardState?
    /// The one-time "Press and hold a word to hear it" hint.
    private(set) var showWordHint = false
    /// "Where was I?": the last sentences read before the stop point.
    private(set) var recapText: String?
    private(set) var restPrompt: RestReminder.Prompt?
    /// One word at a time is on show (Labs). The page is hidden meanwhile.
    private(set) var oneWord: OneWordPlayer?
    /// The buttons of the study session are in the strip.
    private(set) var showSessionTools = false
    /// The look was changed: the settings from before, and what the note says.
    private(set) var lookChange: LookChange?

    struct LookChange: Equatable {
        let before: ReaderSettings
        let message: String
    }

    let pictures = PictureStore()

    var hasPage: Bool { place != nil }
    /// Share of the text that ends on or before what is on show, 0...100.
    var percent: Int { isFinished ? 100 : place?.percent ?? 0 }

    /// What the strip above the bottom bar shows.
    func strip(guide: Bool) -> ReaderStripRule.Shown {
        ReaderStripRule.shown(ReaderStripState(
            wordCard: wordCard != nil, timeForBreak: study.isFinishing && !isListening,
            sessionTools: showSessionTools && study.isRunning, voiceIsAway: voiceIsAway, listening: isListening,
            lookChanged: lookChange != nil, recap: recapText != nil, rest: restPrompt != nil, sleepEnded: sleepEnded,
            tiredEyes: showTiredNudge, wordHint: showWordHint, guide: guide))
    }

    // MARK: Private state

    private let documentID: UUID
    private let library: LibraryModel
    private let study: StudyModel
    private let defaults: UserDefaults
    /// Words that were on show, and for how many seconds, while the person read in silence.
    @ObservationIgnored private let recordPace: (Int, Double) -> Void

    @ObservationIgnored private(set) var text = ReadingText(blocks: [])
    @ObservationIgnored private var chapters: [Chapter] = []
    @ObservationIgnored private var language: String?
    @ObservationIgnored private var script: Script = .latin
    @ObservationIgnored private var isLoaded = false
    @ObservationIgnored private var startPosition = 0
    @ObservationIgnored private var inputs: SurfaceInputs?
    /// The line of the reading guide from an earlier visit, for the first layout.
    @ObservationIgnored private var guideToRestore: Int?
    /// The reader is off the screen. Late callbacks do nothing any more.
    @ObservationIgnored private(set) var hasLeft = false

    @ObservationIgnored private(set) var features = ReaderFeatures.initial

    // The voice
    @ObservationIgnored private var speaker: Speaker?
    @ObservationIgnored private var run: SpokenRun?
    /// The word behind the last one the voice will say before it asks for more.
    @ObservationIgnored private var runEnd = 0
    /// The voice does not read this word or any after it: a break, or the end of the chapter of a session.
    @ObservationIgnored private var voiceStop: Int?
    /// The word last spoken: where Listen goes on after a pause.
    @ObservationIgnored private var spokenWord: Int?
    /// A picture is described. Nothing is marked meanwhile.
    @ObservationIgnored private var isAtPicture = false
    @ObservationIgnored private var pictureWait: Task<Void, Never>?
    /// The study session wants a break, and the voice finishes its sentence first.
    @ObservationIgnored private var breakAfterSentence = false
    /// The voice stopped for a break and goes on after it.
    @ObservationIgnored private var listenAfterBreak = false
    @ObservationIgnored private var toldStudySpeaking = false
    /// Voices that do not say which word they speak. The same for every text, so each is found out once.
    private static var voicesWithoutWords: Set<String> = []

    @ObservationIgnored private var wordSpeaker: WordSpeaker?
    /// The reader opened with "listen now": start as soon as the first page is on show.
    @ObservationIgnored private var listenWhenReady = false
    @ObservationIgnored private var wordHintOffered = false
    /// Turns since the hint or the "Put it back" note appeared. After a few they go away by themselves.
    @ObservationIgnored private var turnsSinceHint = 0
    @ObservationIgnored private var turnsSinceLook = 0
    private static let noteTurns = 3

    // Timers, reminders, lock screen, interruptions
    @ObservationIgnored private var restClock = RestReminder()
    @ObservationIgnored private var timers = ListeningTimers(tiredNudgeMinutes: 0, sleepTimerMinutes: 0)
    @ObservationIgnored private var tickTask: Task<Void, Never>?
    /// The sleep timer chosen in the strip. nil = the Settings default.
    @ObservationIgnored private var sleepChoice: Int?
    @ObservationIgnored private var nudgeShown = false
    @ObservationIgnored private var isForeground = true
    @ObservationIgnored private var backgroundedAt: Date?
    @ObservationIgnored private var nowPlaying: NowPlayingController?
    @ObservationIgnored private var audioObservers: [NSObjectProtocol] = []
    /// A phone call or Siri stopped the voice: carry on when the system says to.
    @ObservationIgnored private var resumeAfterInterruption = false
    @ObservationIgnored private var pausedForPlus = false
    /// Asked once per launch, so locking the phone while listening does not become a nag.
    private static var askedAboutBackground = false
    private static let tickSeconds: UInt64 = 10

    /// The last thing the person did, and the last time other words came on show.
    @ObservationIgnored private var lastTouch = Date()
    @ObservationIgnored private var lastTurn = Date()
    /// Since when the words on show are read in silence. nil when something came in between.
    @ObservationIgnored private var readingSince: Date?

    private var surface: any ReadingSurface {
        switch shown {
        case .pages(let pages): return pages
        case .scroll(let scroll): return scroll
        }
    }

    init(documentID: UUID, library: LibraryModel, study: StudyModel, defaults: UserDefaults = .standard,
         recordPace: @escaping (Int, Double) -> Void = { _, _ in }) {
        self.documentID = documentID
        self.library = library
        self.study = study
        self.defaults = defaults
        self.recordPace = recordPace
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
        let prepared = ReaderMemory.shared.prepared(doc)
        title = doc.title
        text = prepared.text
        chapters = prepared.chapters
        language = prepared.language
        script = prepared.script
        startPosition = text.total > 0 ? min(max(0, doc.position), text.total - 1) : 0
        isEmpty = text.total == 0
        isLoaded = true
        if let stay = ReaderMemory.shared.takeStay(for: documentID) {
            sleepChoice = features.sleepTimerAllowed ? stay.sleepChoice : nil
            nudgeShown = stay.nudgeShown
            restClock = stay.restClock
            timers = stay.timers
            pushTimerSettings()
            // Another word than the one saved then: a new place was chosen in between.
            if stay.word == startPosition {
                guideToRestore = stay.guide
                spokenWord = stay.paused
            }
        } else {
            offerRecap(lastLeft: ReaderLastLeft.date(documentID, defaults: defaults), stop: startPosition)
        }
        if isEmpty { listenWhenReady = false }
    }

    /// Lays the text out for these settings and this much room. `settings` are the settings as drawn (`effective()`), so the
    /// Comfort filter is already in them, and `textColor` is the ink of the drawn page. Does nothing when nothing changed that
    /// moves a line. Otherwise the word at the top stays at the top, also between Pages and Scroll, and the voice goes on.
    func configure(settings: ReaderSettings, textColor: UInt32, available: CGSize, captionRoom: CGFloat) {
        load()
        guard isLoaded, !isEmpty, available.width > 8, available.height > 8 else { return }
        let next = SurfaceInputs(style: drawnStyle(settings), textColor: textColor, cpl: settings.cpl,
                                 showPictures: settings.showPictures, captionRoom: captionRoom, available: available)
        let changesLayout = settings.layout != layout
        if next == inputs, place != nil, !changesLayout { return }
        endScroll()
        let isFirst = place == nil
        let word = place?.firstWord ?? startPosition
        let guide = place?.line.lowerBound ?? guideToRestore
        guideToRestore = nil
        inputs = next
        if changesLayout {
            surface.mark(word: nil, sentence: nil)
            switch settings.layout {
            case .pages: shown = .pages(PagedSurface())
            case .scroll: shown = .scroll(makeScroll())
            }
        }
        surface.layOut(text, inputs: next, keeping: word, guide: guide)
        place = surface.place
        if !isFinished { followVoice() }
        placeChanged(from: nil)
        mark()
        guard isFirst, place != nil else { return }
        if listenWhenReady { startPendingListening() } else { offerWordHintOnce() }
    }

    private var layout: ReadingLayout {
        if case .scroll = shown { return .scroll }
        return .pages
    }

    private func makeScroll() -> ScrollSurface {
        let made = ScrollSurface(pictures: pictures)
        made.onFingerDown = { [weak self] in self?.fingerScrolls() }
        made.onRest = { [weak self] old in self?.fingerScrolled(from: old) }
        made.onPullPastEnd = { [weak self] in self?.nextPage() }
        made.onPress = { [weak self] hit in self?.pressed(hit) }
        made.onDoubleTap = { [weak self] word in self?.listenFromSentence(word: word) }
        made.onTurn = { [weak self] next in
            if next { self?.nextPage() } else { self?.previousPage() }
        }
        made.wantsPicture = { [weak self] word, size in self?.loadPicture(word, room: size) }
        made.actions = spokenActions
        return made
    }

    /// What VoiceOver offers besides reading.
    var spokenActions: [(name: String, run: @MainActor () -> Void)] {
        [(String(localized: "Next page"), { [weak self] in self?.nextPage() }),
         (String(localized: "Previous page"), { [weak self] in self?.previousPage() }),
         (String(localized: "Next line"), { [weak self] in self?.stepLine(1) }),
         (String(localized: "Previous line"), { [weak self] in self?.stepLine(-1) }),
         (String(localized: "Hear word at line"), { [weak self] in self?.hearWordAtLine() }),
         (String(localized: "Listen from this line"), { [weak self] in self?.listenFromGuideLine() })]
    }

    /// The pictures on the page and on its neighbours.
    func loadPictures(of pages: PagedSurface) {
        guard !text.pictureWords.isEmpty else { return }
        let near = pages.picturesNear()
        pictures.keep(only: Set(near.map(\.word)))
        for slot in near { loadPicture(slot.word, room: CGSize(width: pages.columnWidth, height: slot.height)) }
    }

    private func loadPicture(_ word: Int, room: CGSize) {
        guard let picture = text.picture(word), !picture.file.isEmpty, let doc = library.document(documentID) else { return }
        pictures.want(word, at: library.pictureURL(picture, of: doc),
                      pixels: CGFloat(PictureRoom.longestSide(picture, width: Double(room.width), height: Double(room.height)))
                          * UITraitCollection.current.displayScale)
    }

    /// The style the text is laid out in. The line height is raised to the floor this document's language needs for its
    /// accents (`ReaderLineHeight.drawn`); only this class knows the language.
    private func drawnStyle(_ settings: ReaderSettings) -> ReaderStyle {
        ReaderStyle(fontId: settings.fontId, sizePt: settings.sizePt, letterEm: settings.letterEm,
                    lineHeight: ReaderLineHeight.drawn(settings.lineHeight, language: language),
                    paragraphSpacing: settings.paragraphSpacing, boldStarts: features.boldStarts, script: script)
    }

    /// Other words are on show, or the same ones in another layout. `old` is nil when nobody read on.
    private func placeChanged(from old: ReadingPlace?) {
        guard let now = surface.place else { return }
        if place != now { place = now }
        let number = Chapters.current(chapters, at: now.firstWord).flatMap { ReaderWords.number(of: $0, in: chapters) }
        if chapterNumber != number { chapterNumber = number }
        if old != nil { lastTurn = Date() }
        readingSince = isListening || !isForeground ? nil : Date()
        persist()
        publishNowPlaying()
        updateAwake()
    }

    // MARK: Moving through the text

    func nextPage() {
        touched()
        guard !isFinished, hasPage else { return }
        endScroll()
        let old = place
        switch surface.forward() {
        case .stayed: finish()
        case .line, .turned: personMoved(from: old)
        }
    }

    func previousPage() {
        touched()
        if isFinished {
            isFinished = false
            readingSince = nil
            return
        }
        endScroll()
        let old = place
        if surface.back() != .stayed { personMoved(from: old) }
    }

    /// One step of the reading guide: 1 down, -1 up. Past the last line the text moves on, before the first it moves back.
    func stepLine(_ delta: Int) {
        touched()
        guard !isFinished, hasPage else { return }
        restClock.noteActivity(now: Date())
        endScroll()
        let old = place
        switch surface.stepLine(delta) {
        case .stayed:
            if delta > 0 { finish() }
        case .line:
            place = surface.place
            // The guide is where the person reads now, so Listen starts there and not at the old place.
            if !isListening { spokenWord = nil }
            announceLine()
        case .turned:
            personMoved(from: old)
        }
    }

    /// The person turned the page, whatever they used for it. The voice goes along; a place where it was paused is forgotten.
    private func personMoved(from old: ReadingPlace?) {
        notePace(from: old)
        placeChanged(from: old)
        closeCards()
        if isListening {
            if let place { moveVoice(to: place.firstWord) }
        } else {
            spokenWord = nil
            mark()
        }
        afterPersonMoved(from: old)
        announcePercent()
    }

    private func fingerScrolls() {
        touched()
        closeWordCard()
        recapText = nil
    }

    /// A finger moved the text and it came to rest. The voice goes on where it is.
    private func fingerScrolled(from old: ReadingPlace?) {
        guard !hasLeft else { return }
        touched()
        if surface.place?.visible == old?.visible {
            placeChanged(from: nil)
            if voiceIsAway, let word = spokenWord, place?.visible.contains(word) == true { voiceIsAway = false }
            // The voice may have read on beyond the screen while the finger was down.
            followVoice()
            return
        }
        notePace(from: old)
        placeChanged(from: old)
        if let word = spokenWord, let place {
            let seen = place.visible.contains(word)
            if isListening { voiceIsAway = !seen } else if !seen { spokenWord = nil }
        }
        afterPersonMoved(from: old)
    }

    /// Something else is about to move the text: a text that still rolls stops first, and its place counts.
    private func endScroll() {
        guard surface.isMoving else { return }
        let old = place
        surface.settle()
        fingerScrolled(from: old)
    }

    private func afterPersonMoved(from old: ReadingPlace?) {
        if showWordHint {
            turnsSinceHint += 1
            if turnsSinceHint >= Self.noteTurns { showWordHint = false }
        }
        if lookChange != nil {
            turnsSinceLook += 1
            if turnsSinceLook >= Self.noteTurns { lookChange = nil }
        }
        noteRest()
        if let old, let place, !isListening, ChapterRule.passedEnd(from: old.firstWord, to: place.firstWord, in: chapters) {
            study.chapterEnded()
        }
    }

    private func closeCards() {
        closeWordCard()
        recapText = nil
    }

    /// The end of the text.
    private func finish() {
        if isListening { stopListening() }
        spokenWord = nil
        notePace(to: text.total, from: place)
        closeCards()
        showWordHint = false
        lookChange = nil
        restPrompt = nil
        mark()
        readingSince = nil
        isFinished = true
        library.markFinished(documentID, true)
        study.chapterEnded()
        if UIAccessibility.isVoiceOverRunning { UIAccessibility.post(notification: .screenChanged, argument: nil) }
    }

    func readAgain() {
        touched()
        library.startOver(documentID)
        isFinished = false
        let old = place
        surface.show(0, .atTop)
        placeChanged(from: old)
    }

    /// The words of a range as VoiceOver says them.
    private func words(_ range: Range<Int>) -> String {
        Segmentation.spoken((PictureText.run(range, in: text, describing: true)?.words ?? []).filter { !$0.isEmpty })
    }

    private func announceLine() {
        guard UIAccessibility.isVoiceOverRunning, let line = place?.line else { return }
        var said = words(line)
        if said.isEmpty, text.isPicture(line.lowerBound) { said = String(localized: "Picture") }
        if !said.isEmpty { UIAccessibility.post(notification: .announcement, argument: said) }
    }

    private func announcePercent() {
        guard UIAccessibility.isVoiceOverRunning else { return }
        UIAccessibility.post(notification: .pageScrolled, argument: ReaderWords.percentRead(percent))
    }

    // MARK: Listening

    func toggleListening(fromGuide: Bool) {
        touched()
        guard isListening else { return startListening(fromGuide: fromGuide) }
        // Somebody who scrolled away and then stops the voice reads on where they are.
        let forgets = voiceIsAway
        pauseListening()
        if forgets { spokenWord = nil }
    }

    /// From the word last spoken, else the first word of the guide's line, else the first word on show.
    func startListening(fromGuide: Bool = false) {
        guard hasPage, !hasLeft else { return }
        endScroll()
        if isFinished { readAgain() }
        guard let place else { return }
        // One voice at a time: a word being said stops, and the notes have done their job.
        closeWordCard(releaseAudio: false)
        showWordHint = false
        showTiredNudge = false
        sleepEnded = false
        recapText = nil
        restPrompt = nil
        lookChange = nil
        resumeAfterInterruption = false
        listenAfterBreak = false
        voiceIsAway = false
        readingSince = nil
        if features.lockScreenAllowed { installRemoteControls() }
        observeAudioSession()
        isListening = true
        speak(at: spokenWord ?? (fromGuide ? place.line.lowerBound : place.firstWord))
        tick()
        publishNowPlaying()
    }

    /// Stops the voice and keeps its place: Listen goes on from the last word spoken. `forInterruption`: the system took the
    /// audio, and Listen carries on by itself when it is allowed to.
    func pauseListening(forInterruption: Bool = false) {
        if !forInterruption { resumeAfterInterruption = false }
        silence()
        speaker?.stop()
    }

    private func stopListening() {
        silence()
        spokenWord = nil
        speaker?.stop()
    }

    private func silence() {
        isListening = false
        voiceIsAway = false
        pictureWait?.cancel()
        pictureWait = nil
        breakAfterSentence = false
        voiceStop = nil
        run = nil
        isAtPicture = false
        mark()
        readingSince = nil
        refreshSleepLabel()
        publishNowPlaying()
        tellStudy()
    }

    /// Brings the voice to `word`, for example after "Back 5 s". A break that waited for a sentence waits for the new one.
    private func moveVoice(to word: Int) {
        voiceIsAway = false
        breakAfterSentence = false
        speak(at: word)
    }

    /// Says what comes at `word`, and keeps going until something is to be heard. `goingOn`: the words before were just said,
    /// so the place to stop at stays; found anew it would be the end of the next chapter.
    private func speak(at word: Int, goingOn: Bool = false) {
        pictureWait?.cancel()
        pictureWait = nil
        run = nil
        isAtPicture = false
        var word = word
        if !breakAfterSentence, !goingOn || voiceStop == nil || !study.isRunning { voiceStop = chapterStop(from: word) }
        while true {
            switch VoicePlan.next(at: word, in: text, stopAt: voiceStop, screenEnd: screenEnd(for: word)) {
            case .say(let range):
                guard let next = PictureText.run(range, in: text), !next.isSilent else {
                    word = range.upperBound
                    continue
                }
                say(next, upTo: range.upperBound)
                return
            case .picture(let picture):
                speaker?.stop()
                let old = place
                spokenWord = picture
                isAtPicture = true
                followVoice()
                mark()
                if features.describesPictures, let said = PictureText.run(picture..<(picture + 1), in: text, describing: true),
                   !said.isSilent {
                    say(said, upTo: picture + 1)
                    return
                }
                if isForeground, let place,
                   VoicePlan.waits(at: picture, visible: place.visible, justShown: old?.visible != place.visible, in: text) {
                    wait(at: picture)
                    return
                }
                isAtPicture = false
                word = picture + 1
            case .stop:
                reachedStop(at: word)
                return
            case .end:
                finish()
                return
            }
        }
    }

    private func say(_ next: SpokenRun, upTo end: Int) {
        run = next
        runEnd = end
        spokenWord = next.firstWord
        followVoice()
        mark()
        let voice = speaker ?? makeSpeaker()
        voice.start(Speaker.Request(text: next.text, words: next.words, wordOffsets: next.wordOffsets,
                                    rate: features.speechRate, voiceId: features.voiceId, languageCode: language))
        tellStudy()
    }

    private func wait(at picture: Int) {
        tellStudy()
        pictureWait = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(VoicePlan.pictureSeconds * 1_000_000_000))
            guard !Task.isCancelled, let self, self.isListening else { return }
            self.speak(at: picture + 1, goingOn: true)
        }
    }

    /// Two kinds of voices read only as far as the text on show: the natural one on pages, because it guesses the word inside
    /// a sentence, and any that never says which word it speaks.
    private func screenEnd(for word: Int) -> Int? {
        let blind = Self.voicesWithoutWords.contains(voiceKey)
        guard blind || layout == .pages && Speaker.naturalVoice(voiceId: features.voiceId, languageCode: language) != nil,
              let place, !voiceIsAway, word < min(text.total, voiceStop ?? .max), !text.isPicture(word) else { return nil }
        if place.visible.contains(word) { return place.visible.upperBound }
        // The text follows first, so that its new end is known.
        surfaceFollows(word)
        return self.place.flatMap { $0.visible.contains(word) ? $0.visible.upperBound : nil }
    }

    private var voiceKey: String { "\(features.voiceId ?? "") \(language ?? "")" }

    private func makeSpeaker() -> Speaker {
        let made = Speaker()
        made.onWord = { [weak self] index in self?.voiceSays(index) }
        made.onFinish = { [weak self] in self?.voiceFinished() }
        made.onInterrupted = { [weak self] in self?.voiceWasInterrupted() }
        made.onNoWords = { [weak self] in self?.voiceTellsNoWords() }
        speaker = made
        return made
    }

    private func voiceSays(_ index: Int) {
        guard isListening, let run, run.words.indices.contains(index) else { return }
        let word = run.firstWord + index
        if word != spokenWord {
            spokenWord = word
            if voiceIsAway, place?.visible.contains(word) == true { voiceIsAway = false }
            followVoice()
            mark()
        }
        studyChanged()
    }

    private func voiceFinished() {
        guard isListening, run != nil else { return }
        speak(at: runEnd, goingOn: true)
    }

    private func voiceTellsNoWords() {
        guard isListening, Self.voicesWithoutWords.insert(voiceKey).inserted, let word = spokenWord,
              let place, runEnd > place.visible.upperBound else { return }
        // It just began. From here on it reads only what is on show.
        speak(at: word)
    }

    private func voiceWasInterrupted() {
        // The system took the audio (a call, Siri, another app). Listen carries on when it gives it back.
        guard isListening else { return }
        resumeAfterInterruption = true
        silence()
    }

    /// Brings the spoken word on show, unless the person is somewhere else in the text or moves it just now.
    private func followVoice() {
        guard isListening, !voiceIsAway, let word = spokenWord else { return }
        surfaceFollows(word)
    }

    private func surfaceFollows(_ word: Int) {
        guard !surface.isMoving else { return }
        let old = place
        if surface.show(word, .ifNeeded) { placeChanged(from: old) }
    }

    func backToVoice() {
        touched()
        endScroll()
        voiceIsAway = false
        followVoice()
        mark()
    }

    /// The word being spoken and its sentence, as the person wants them marked. Nothing while the voice is silent.
    private func mark() {
        guard isListening, !isAtPicture, let word = spokenWord else {
            surface.mark(word: nil, sentence: nil)
            return
        }
        surface.mark(word: features.highlight.showsWord ? word : nil,
                     sentence: features.highlight.showsSentence ? text.sentence(at: word) : nil)
    }

    // MARK: Listen on open

    /// The reader was opened with "Listen" (`AppModel.listenOnOpen`). The first page may not be there yet.
    func listenWhenPageIsReady() {
        guard !isMissing, !isEmpty else { return }
        listenWhenReady = true
        startPendingListening()
    }

    private func startPendingListening() {
        guard listenWhenReady, hasPage else { return }
        listenWhenReady = false
        startListening()
    }

    // MARK: Jumping while listening

    /// About `seconds` of listening forward, or back when negative (lock screen and headset).
    func skip(seconds: Double) {
        guard hasPage, text.total > 0 else { return }
        endScroll()
        let here = spokenWord ?? place?.firstWord ?? 0
        let target = ListenProgress.skipTarget(from: here, seconds: seconds, speed: features.speechRate, totalWords: text.total)
        let old = place
        isFinished = false
        surface.show(target, .atTop)
        placeChanged(from: old)
        closeCards()
        if isListening {
            moveVoice(to: target)
        } else {
            spokenWord = nil
            mark()
        }
    }

    /// Most words looked at when going back. Five seconds is about 15 words even at the slowest speed.
    private static let backWordsLimit = 80

    /// About five seconds back, by the estimated speaking time of the words before.
    func backFiveSeconds() {
        touched()
        endScroll()
        guard isListening, let here = spokenWord ?? place?.firstWord else { return }
        let lo = max(0, here - Self.backWordsLimit)
        guard here > lo, let before = PictureText.run(lo..<(here + 1), in: text) else {
            moveVoice(to: here)
            return
        }
        let durations = SpeechPlan.estimatedDurations(words: before.words, rate: features.speechRate)
        let target = lo + SpeechPlan.wordIndex(goingBack: 5, from: here - lo, durations: durations)
        moveVoice(to: PictureText.readable(from: target, forward: true, in: text) ?? target)
    }

    /// A double tap on a word: listen from the start of its sentence, never from before the text on show.
    func listenFromSentence(word: Int) {
        touched()
        guard let place, !isFinished else { return }
        let start = SentenceMath.listenStart(tappedWord: word, sentences: text.sentence(at: word).map { [$0] } ?? [],
                                             pageWords: place.visible)
        closeWordCard(releaseAudio: false)
        recapText = nil
        if isListening {
            moveVoice(to: start)
        } else {
            spokenWord = start
            startListening()
        }
    }

    /// "Listen from this line": of the guide for VoiceOver, of the pressed word on the word card.
    func listenFromGuideLine() {
        guard let line = place?.line, !line.isEmpty else { return }
        listenFromSentence(word: line.lowerBound)
    }

    func listenFromCardLine() {
        guard let word = wordCard?.word else { return }
        let line = surface.line(of: word)
        listenFromSentence(word: line.isEmpty ? word : line.lowerBound)
    }

    // MARK: Study session

    /// Something about the session changed, or may have changed. Also asked at every spoken word: with the screen off no view
    /// would notice.
    func studyChanged() {
        if study.overlay != nil || study.isFinishing {
            if study.overlay != nil {
                readingSince = nil
                if wordCard != nil { closeWordCard() }
            }
            if isListening { breakAtSentenceEnd() }
        } else if listenAfterBreak {
            listenAfterBreak = false
            if study.isRunning, !hasLeft { startListening() }
        } else if breakAfterSentence {
            // The session was ended or paused in between.
            breakAfterSentence = false
            voiceStop = nil
        }
        if !study.isRunning, showSessionTools { showSessionTools = false }
        if study.isRunning {
            if restPrompt != nil { restPrompt = nil }
            if showTiredNudge { showTiredNudge = false }
        }
    }

    /// The voice says its sentence to the end and stops there.
    private func breakAtSentenceEnd() {
        guard !breakAfterSentence else { return }
        breakAfterSentence = true
        // The person chose in Settings not to wait for the sentence.
        if study.overlay != nil, !study.settings.finishSentence { return reachedStop(at: spokenWord ?? 0) }
        guard let run, let word = spokenWord, !isAtPicture, let sentence = text.sentence(at: word) else {
            if pictureWait != nil { reachedStop(at: (spokenWord ?? 0) + 1) } else { voiceStop = runEnd }
            return
        }
        if sentence.upperBound >= runEnd {
            voiceStop = sentence.upperBound
        } else if let last = speaker?.finish(after: sentence.upperBound - 1 - run.firstWord) {
            runEnd = run.firstWord + last + 1
            voiceStop = runEnd
        } else if study.overlay != nil {
            // This voice cannot say where it is, and the break has begun.
            reachedStop(at: word)
        } else {
            voiceStop = runEnd
        }
    }

    /// The end of the chapter a "One chapter" session runs in.
    private func chapterStop(from word: Int) -> Int? {
        guard study.isRunning, study.session?.plan.kind == .chapter else { return nil }
        let end = ChapterRule.end(after: word, in: chapters, total: text.total)
        return end < text.total ? end : nil
    }

    private func reachedStop(at word: Int) {
        let forBreak = breakAfterSentence
        pauseListening()
        spokenWord = min(word, max(0, text.total - 1))
        if forBreak { study.sentenceEnded() } else { study.chapterEnded() }
        if study.overlay != nil {
            listenAfterBreak = true
        } else {
            startListening()
        }
    }

    /// "Time for a break" in silence, and its button.
    func takeBreak() {
        touched()
        study.sentenceEnded()
    }

    func toggleSessionTools() {
        touched()
        showSessionTools.toggle()
    }

    /// The study sound gets quieter while a voice speaks.
    private func tellStudy() {
        let speaking = isListening || wordSpeaker?.isSpeaking == true
        guard speaking != toldStudySpeaking else { return }
        toldStudySpeaking = speaking
        study.voiceIsSpeaking(speaking)
    }

    // MARK: Settings and Plus

    /// Call on appear (before `load()`) and whenever the settings or the Plus unlock change.
    func apply(_ next: ReaderFeatures) {
        let old = features
        features = next
        guard !hasLeft else { return }
        if !next.sleepTimerAllowed { sleepChoice = nil }
        if !next.restReminder { restPrompt = nil }
        if !next.recapEnabled { recapText = nil }
        if !next.oneWordAvailable, oneWord != nil { closeOneWord() }
        if old.lockScreenAllowed, !next.lockScreenAllowed {
            nowPlaying?.remove()
            nowPlaying = nil
        } else if !old.lockScreenAllowed, next.lockScreenAllowed, isListening {
            installRemoteControls()
            publishNowPlaying()
        }
        if isListening {
            if old.highlight != next.highlight { mark() }
            // A voice cannot change while it speaks: it begins again at the same word.
            if old.speechRate != next.speechRate || old.voiceId != next.voiceId, let word = spokenWord { speak(at: word) }
        }
        pushTimerSettings()
        startTicking()
        updateAwake()
    }

    /// The look was changed in the panel or with the Comfort button. The strip offers the way back.
    func offerPutBack(_ before: ReaderSettings, message: String) {
        lookChange = LookChange(before: before, message: message)
        turnsSinceLook = 0
    }

    func forgetLookChange() {
        lookChange = nil
    }

    /// A panel lies over the page.
    func panelOpened() {
        touched()
        closeCards()
        readingSince = nil
    }

    // MARK: Front and background

    /// The reader says whether the app is on screen. Coming back after 15 minutes or more offers "Where was I?".
    func setForeground(_ active: Bool) {
        let wasForeground = isForeground
        isForeground = active
        if !active {
            if wasForeground { backgroundedAt = Date() }
            readingSince = nil
            ReaderLastLeft.mark(documentID, at: Date(), defaults: defaults)
        } else {
            lastTouch = Date()
            if let away = backgroundedAt {
                backgroundedAt = nil
                if !isListening, oneWord == nil, !isFinished, let stop = place?.firstWord { offerRecap(lastLeft: away, stop: stop) }
            }
            if place != nil, !isListening { readingSince = Date() }
            studyChanged()
        }
        updateAwake()
    }

    /// Without Plus there is no listening with the screen off, so the voice pauses and keeps its place.
    func didEnterBackground() {
        oneWord?.pause()
        guard isListening else { return }
        if voiceIsAway {
            // Nobody looks at the page now, so it goes where the voice is.
            voiceIsAway = false
            followVoice()
            library.flushPendingPosition()
        }
        guard !features.lockScreenAllowed else { return }
        pauseListening()
        pausedForPlus = true
    }

    /// True once, on the return after the voice was paused because listening in the background is part of Plus.
    func takeBackgroundPausePrompt() -> Bool {
        defer { pausedForPlus = false }
        guard pausedForPlus, !Self.askedAboutBackground else { return false }
        Self.askedAboutBackground = true
        return true
    }

    // MARK: Keeping the screen on

    /// The person did something.
    func touched() {
        lastTouch = Date()
        updateAwake()
    }

    private func updateAwake() {
        let wanted = features.keepsScreenOn && hasPage && !hasLeft && oneWord == nil
        ScreenAwake.shared.keep(.reading, ScreenAwakeRule.keepsOn(wanted: wanted, inFront: isForeground, now: Date(),
                                                                  lastTouch: lastTouch, lastTurn: lastTurn))
    }

    // MARK: Timers

    private var effectiveSleepMinutes: Int {
        features.sleepTimerAllowed ? (sleepChoice ?? features.sleepTimerMinutes) : 0
    }

    private func pushTimerSettings() {
        timers.configure(tiredNudgeMinutes: features.tiredNudgeMinutes, sleepTimerMinutes: effectiveSleepMinutes)
        if sleepMinutes != effectiveSleepMinutes { sleepMinutes = effectiveSleepMinutes }
        if features.tiredNudgeMinutes == 0, showTiredNudge { showTiredNudge = false }
    }

    /// The sleep button: off, 10, 15, 30, 45, 60 and off again. The count starts again when it is changed.
    func cycleSleepTimer() {
        touched()
        guard features.sleepTimerAllowed, !hasLeft else { return }
        sleepChoice = SleepTimer.next(after: effectiveSleepMinutes)
        pushTimerSettings()
        tick()
    }

    func dismissTiredNudge() { showTiredNudge = false }
    func dismissSleepNote() { sleepEnded = false }
    func dismissWordHint() { showWordHint = false }
    func dismissRecap() { recapText = nil }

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
        // The breaks of a session replace the reminder.
        let reading = isForeground && hasPage && !isListening && oneWord == nil && !study.isRunning && !isFinished
        let events = timers.tick(now: Date(), reading: reading, listening: isListening)
        if events.contains(.showTiredNudge), !isListening, !nudgeShown {
            nudgeShown = true
            showTiredNudge = true
        }
        if events.contains(.sleepNow), isListening {
            // Nothing fades: the voice stops, keeps its place, and the strip says so.
            pauseListening()
            sleepEnded = true
            speaker?.shutdown()
        }
        refreshSleepLabel()
        updateAwake()
    }

    private func refreshSleepLabel() {
        var left: Int?
        if isListening, effectiveSleepMinutes > 0, let seconds = timers.sleepRemaining(now: Date()) {
            left = SleepTimer.minutes(fromRemaining: seconds)
        }
        if left != sleepMinutesLeft { sleepMinutesLeft = left }
    }

    // MARK: Pace, rest reminder, where was I

    private func notePace(from old: ReadingPlace?) {
        if let now = surface.place { notePace(to: now.firstWord, from: old) }
    }

    private func notePace(to next: Int, from old: ReadingPlace?) {
        guard let since = readingSince, let old, !isListening, wordCard == nil, recapText == nil else { return }
        let words = PaceRule.wordsRead(leaving: old.visible, for: next, in: text)
        if words > 0 { recordPace(words, Date().timeIntervalSince(since)) }
    }

    /// Keeps the reading time at every move and offers a rest when one is due and a sentence begins at the top.
    private func noteRest() {
        guard let place else { return }
        let enabled = features.restReminder && !isListening && isForeground && !study.isRunning
        var boundary = false
        if enabled {
            boundary = layout == .pages ? text.startsSentence(place.firstWord)
                                        : text.sentenceStart(in: surface.line(of: place.firstWord)) != nil
        }
        if let prompt = restClock.pageTurned(now: Date(), enabled: enabled, atSentenceBoundary: boundary), restPrompt == nil {
            restPrompt = prompt
        }
    }

    func restDone() {
        touched()
        guard let prompt = restPrompt else { return }
        restClock.done(prompt, now: Date())
        restPrompt = nil
    }

    /// The last two sentences read before `stop`, after 15 minutes or more away.
    private func offerRecap(lastLeft: Date?, stop: Int) {
        guard ResumeRecap.shouldShow(lastRead: lastLeft, now: Date(), position: stop, enabled: features.recapEnabled),
              !listenWhenReady, let words = ResumeRecap.recapText(text, before: stop) else { return }
        recapText = words
    }

    // MARK: Word card (press and hold)

    func pressed(_ hit: SurfaceHit) {
        touched()
        switch hit {
        case .word(let word): openWordCard(word: word)
        case .picture(let word): describePicture(word)
        }
    }

    /// Says what a picture shows. There is no card: the picture is on show.
    private func describePicture(_ word: Int) {
        guard let picture = text.picture(word) else { return }
        if isListening { pauseListening() }
        closeWordCard(releaseAudio: false)
        let said = PictureText.spoken(picture)
        sayAloud(said.isEmpty ? String(localized: "Picture") : said)
    }

    /// VoiceOver's "Hear word at line": the first word of the guide's line, and each time again the next one, round and round.
    func hearWordAtLine() {
        guard let line = place?.line, !line.isEmpty else { return }
        if text.isPicture(line.lowerBound) { return describePicture(line.lowerBound) }
        var word = line.lowerBound
        if let open = wordCard?.word, line.contains(open), open + 1 < line.upperBound { word = open + 1 }
        openWordCard(word: word)
    }

    /// Opens the card for a word and says it once. The voice pauses first and keeps its place; the page stays as it is.
    func openWordCard(word: Int) {
        guard let token = text.token(word), token != TextModel.pictureWord else { return }
        let language = self.language
        let number = NumberReading.read(token, language: language)
        guard let content = WordCardLogic.content(token: token, number: number,
                                                  breaks: { WordSyllables.breaks(in: $0, language: language) })
        else { return }
        if isListening { pauseListening() }
        showWordHint = false
        recapText = nil
        readingSince = nil
        wordCard = WordCardState(word: word, content: content,
                                 canLookUp: number == nil && DictionaryLookup.hasDefinition(content.spoken))
        sayWordAgain()
    }

    func sayWordAgain() {
        touched()
        if let card = wordCard { sayAloud(card.content.spoken) }
    }

    /// The iPhone's own dictionary. The card stays open underneath.
    func lookUpWord() {
        touched()
        guard let card = wordCard, card.canLookUp else { return }
        wordSpeaker?.stop()
        tellStudy()
        DictionaryLookup.present(card.content.spoken)
    }

    /// Closes the card and silences the word. `releaseAudio` is false when the page voice is about to speak.
    func closeWordCard(releaseAudio: Bool = true) {
        wordSpeaker?.stop()
        if wordCard != nil { wordCard = nil }
        if releaseAudio { releaseAudioAfterWord() }
        tellStudy()
    }

    private func sayAloud(_ words: String) {
        let voice = wordSpeaker ?? makeWordSpeaker()
        voice.speak(words, rate: features.speechRate, voiceId: features.voiceId, languageCode: language)
        tellStudy()
    }

    private func makeWordSpeaker() -> WordSpeaker {
        let made = WordSpeaker()
        made.onFinish = { [weak self] in
            self?.releaseAudioAfterWord()
            self?.tellStudy()
        }
        wordSpeaker = made
        return made
    }

    /// When nothing else needs the audio session, music the person had playing can carry on.
    private func releaseAudioAfterWord() {
        AudioSessionOwner.shared.release(.wordVoice)
        guard !isListening, nowPlaying == nil else { return }
        AudioSessionOwner.shared.release(.pageVoice)
    }

    /// Once ever on this phone: it is marked as shown the moment it is offered.
    private func offerWordHintOnce() {
        guard !wordHintOffered, hasPage, !isListening else { return }
        wordHintOffered = true
        guard WordHint.shouldShow(defaults) else { return }
        WordHint.markShown(defaults)
        showWordHint = true
    }

    // MARK: One word at a time (Labs)

    func openOneWord() {
        touched()
        guard features.oneWordAvailable, oneWord == nil, let place, text.readableTotal > 0 else { return }
        let from = spokenWord ?? place.firstWord
        if isListening { pauseListening() }
        closeCards()
        restPrompt = nil
        readingSince = nil
        isFinished = false
        let player = OneWordPlayer(text: text, start: from, wpm: features.oneWordWPM)
        player.onPause = { [weak self] in self?.persist() }
        oneWord = player
        updateAwake()
    }

    /// Back to the page, at the word last shown.
    func closeOneWord() {
        guard let player = oneWord else { return }
        let word = player.index
        player.onPause = nil
        player.stop()
        oneWord = nil
        spokenWord = nil
        let old = place
        surface.show(word, .ifNeeded)
        placeChanged(from: old)
        mark()
    }

    // MARK: Lock screen, headset buttons, interruptions

    private func installRemoteControls() {
        let controller = nowPlaying ?? NowPlayingController()
        nowPlaying = controller
        controller.install(NowPlayingController.Handlers(
            play: { [weak self] in
                guard let self, !self.isListening else { return }
                self.startListening()
            },
            pause: { [weak self] in self?.pauseListening() },
            toggle: { [weak self] in
                guard let self else { return }
                if self.isListening { self.pauseListening() } else { self.startListening() }
            },
            nextPage: { [weak self] in self?.nextPage() },
            previousPage: { [weak self] in self?.previousPage() },
            skip: { [weak self] seconds in self?.skip(seconds: seconds) }))
    }

    private func publishNowPlaying() {
        guard let nowPlaying, !hasLeft else { return }
        nowPlaying.update(title: title, word: spokenWord ?? place?.firstWord ?? 0, totalWords: text.total,
                          playing: isListening, speed: features.speechRate)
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
                startListening()
            }
        case .ignore:
            break
        }
    }

    /// Headphones unplugged: stop, so the voice never jumps out of the speaker, and never carry on by itself later.
    private func audioRouteChanged(reasonRaw: UInt) {
        guard ListenInterruption.shouldPauseOnRouteChange(reasonRaw: reasonRaw) else { return }
        resumeAfterInterruption = false
        if isListening { pauseListening() }
    }

    // MARK: Saving and leaving

    /// Saves the first word on show, or the word that One word at a time is at.
    func persist() {
        guard let word = oneWord?.index ?? place?.firstWord else { return }
        library.setPosition(documentID, position: word)
    }

    /// Before the app goes away or another screen opens: a rolling text stops, and the place is on the disk.
    func save() {
        guard !hasLeft else { return }
        endScroll()
        persist()
        library.flushPendingPosition()
    }

    /// Leaving the reader: save the place, silence the voice, give the audio session back. `returning`: another screen was
    /// opened from here, and Back leads to this text again.
    func leave(returning: Bool) {
        guard !hasLeft else { return }
        save()
        let word = oneWord?.index ?? place?.firstWord ?? startPosition
        ReaderMemory.shared.keep(returning && hasPage ? ReaderMemory.Stay(
            documentID: documentID, word: word, guide: place?.line.lowerBound, paused: spokenWord,
            sleepChoice: sleepChoice, nudgeShown: nudgeShown, restClock: restClock, timers: timers) : nil)
        if isLoaded { ReaderLastLeft.mark(documentID, at: Date(), defaults: defaults) }
        oneWord?.onPause = nil
        oneWord?.stop()
        tickTask?.cancel()
        tickTask = nil
        for token in audioObservers { NotificationCenter.default.removeObserver(token) }
        audioObservers = []
        resumeAfterInterruption = false
        listenAfterBreak = false
        listenWhenReady = false
        if isListening { silence() }
        closeWordCard(releaseAudio: false)
        hasLeft = true
        nowPlaying?.remove()
        nowPlaying = nil
        speaker?.shutdown()
        speaker = nil
        wordSpeaker?.shutdown()
        wordSpeaker = nil
        updateAwake()
    }

    #if DEBUG
    /// The listening look for the store pictures, without a voice.
    func applyShotListening() {
        guard let words = place?.visible, !words.isEmpty else { return }
        isListening = true
        showWordHint = false
        recapText = nil
        restPrompt = nil
        wordCard = nil
        spokenWord = words.lowerBound + min(14, words.count - 1)
        mark()
        refreshSleepLabel()
    }

    /// The word card for the store pictures: the first long word on show, without a voice.
    func applyShotWordCard() {
        guard let words = place?.visible else { return }
        let letters = { (word: Int) in self.text.token(word)?.unicodeScalars.filter { CharacterSet.letters.contains($0) }.count ?? 0 }
        guard let word = words.first(where: { letters($0) >= 7 }) ?? words.max(by: { letters($0) < letters($1) }),
              let token = text.token(word) else { return }
        let language = self.language
        guard let content = WordCardLogic.content(token: token, breaks: { WordSyllables.breaks(in: $0, language: language) })
        else { return }
        showWordHint = false
        recapText = nil
        restPrompt = nil
        wordCard = WordCardState(word: word, content: content, canLookUp: true)
    }
    #endif
}
