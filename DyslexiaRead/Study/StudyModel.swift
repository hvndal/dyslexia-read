import Foundation
import Observation
import UIKit
import UserNotifications
import DRCore

/// The study session that runs, its sound, and what is saved about both. One object for the whole app, so a session goes on
/// from screen to screen. All rules about time are in `StudySession` (DRCore); this model only gives it the clock, the
/// sound and the screen.
@MainActor
@Observable
final class StudyModel {
    /// A screen of its own over everything else.
    enum Overlay: Equatable {
        /// The break runs.
        case rest
        /// The break is over; nothing starts by itself.
        case restOver
        /// The session is done.
        case done
    }

    /// Always clamped and saved after every change.
    var settings: StudySettings {
        didSet {
            guard settings != oldValue else { return }
            settings.save(defaults)
        }
    }

    /// The session that runs, nil when there is none. Changes only when something a person can see changes, not every second.
    private(set) var session: StudySession?
    /// The same session with the clock of the last second in it.
    @ObservationIgnored private var live: StudySession?
    /// Whole minutes left in this phase, for "18 min". nil without a session or without an end time. 0 means less than a minute.
    private(set) var minutesLeft: Int?
    private(set) var overlay: Overlay?
    /// The sound that is heard now, from a session or a try.
    private(set) var heard: StudySound?
    /// A Plus sound that plays for 20 seconds so a person can hear what it is.
    private(set) var trying: StudySound?

    /// RootView keeps it in step with the purchase.
    var isPlus = false {
        didSet { if isPlus != oldValue { updateSound() } }
    }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let player = StudySoundPlayer()
    @ObservationIgnored private var clock: Task<Void, Never>?
    @ObservationIgnored private var tryTask: Task<Void, Never>?
    @ObservationIgnored private var isFront = true

    /// How long a Plus sound can be heard before it is bought.
    static let tryingSeconds: UInt64 = 20

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.settings = StudySettings.load(defaults)
        self.session = settings.active
        self.live = settings.active
        self.isPlus = PlusEntitlementCache(defaults: defaults).isPlus
        if session != nil { tick() }
    }

    // MARK: Session

    /// True while a session keeps the time, also in its breaks.
    var isRunning: Bool { session.map { $0.phase != .done } ?? false }
    /// True while the time is up and the sentence may still be finished: "Time for a break".
    var isFinishing: Bool { session?.phase == .finishing }
    var isPaused: Bool { session?.isPaused ?? false }

    /// The sound of the session: the chosen one, if it may be used.
    var chosenSound: StudySound? {
        guard let sound = settings.studySound, isPlus || !sound.isPlus else { return nil }
        return sound
    }

    func start(_ plan: StudyPlan, documentID: UUID?) {
        endTrying()
        settings.plan = plan
        if let documentID { settings.lastDocumentID = documentID }
        overlay = nil
        change { $0 = StudySession(plan: plan, documentID: documentID, now: Date()) }
        updateSound()
    }

    func pause() {
        change { $0?.pause(now: Date()) }
        updateSound()
    }

    func resume() {
        change { $0?.resume(now: Date()) }
        updateSound()
    }

    /// The voice finished a sentence, or the person tapped "Time for a break".
    func sentenceEnded() {
        guard isFinishing else { return }
        handle(changing { $0?.sentenceEnded(now: Date()) ?? [] })
    }

    /// The reader reached the end of the chapter (only matters for "One chapter").
    func chapterEnded() {
        guard session?.plan.kind == .chapter else { return }
        handle(changing { $0?.chapterEnded(now: Date()) ?? [] })
    }

    /// "Continue reading" in a break, or after it.
    func readOn() {
        change { $0?.readOn(now: Date()) }
        overlay = nil
        updateSound()
    }

    /// "Continue reading" while the session runs. The sound is quiet after a relaunch or a phone call: start it again.
    func soundGoesOn() { updateSound() }

    func restNow() {
        handle(changing { $0?.restNow(now: Date()) ?? [] })
    }

    /// "End the session".
    func stop() {
        guard session != nil else { return }
        change { $0?.stop(now: Date()) }
        overlay = minutesRead > 0 ? .done : nil
        if overlay == nil { forget() }
        updateSound()
    }

    /// The done screen was closed.
    func closeDone() {
        overlay = nil
        forget()
        updateSound()
    }

    /// Minutes read in this session, breaks not counted.
    var minutesRead: Int { live?.minutesRead(now: Date()) ?? 0 }

    // MARK: Sound

    /// Choose the background sound, nil for none. It is heard at once, so the choice is made with the ears.
    func choose(_ sound: StudySound?) {
        endTrying()
        settings.sound = sound?.rawValue ?? ""
        if sound != nil && !isRunning { tryOut(sound) } else { updateSound() }
    }

    /// Hear a sound for a short while without choosing it: a Plus sound before buying, or a sample in Settings.
    func tryOut(_ sound: StudySound?) {
        endTrying()
        guard let sound else { return }
        trying = sound
        updateSound()
        tryTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.tryingSeconds * 1_000_000_000)
            guard !Task.isCancelled else { return }
            self?.endTrying()
        }
    }

    func endTrying() {
        tryTask?.cancel()
        tryTask = nil
        guard trying != nil else { return }
        trying = nil
        updateSound()
    }

    func setVolume(_ volume: Double) {
        settings.volume = min(max(volume, StudySettings.volumeRange.lowerBound), StudySettings.volumeRange.upperBound)
        player.setVolume(settings.volume)
    }

    /// The reader says when a voice starts and stops.
    func voiceIsSpeaking(_ speaking: Bool) {
        player.duck(speaking && settings.quieterWhileListening)
    }

    private func updateSound() {
        let reading = session?.phase == .reading || session?.phase == .finishing
        let sound = trying ?? (reading && !isPaused ? chosenSound : nil)
        heard = sound
        guard let sound else {
            player.stop()
            return
        }
        let volume = settings.volume
        Task { [player] in await player.play(sound, volume: volume) }
    }

    // MARK: Clock

    /// RootView calls this when the app comes to the front or leaves it. The session goes by the wall clock, so time spent
    /// elsewhere counts, and nothing has to run in the background for it.
    func setFront(_ front: Bool) {
        isFront = front
        if front {
            StudyNotice.cancel()
            tick()
        } else {
            if settings.active != live { settings.active = live }
            if settings.notify, let live, !live.isPaused, let ends = live.phaseEnds {
                StudyNotice.schedule(at: ends, resting: live.phase == .resting)
            }
        }
        keepAwake()
    }

    private func tick() {
        guard live != nil else { return }
        handle(changing { $0?.tick(now: Date()) ?? [] })
        // A session left in its last phase shows where it stands again after a relaunch.
        switch session?.phase {
        case .resting: overlay = .rest
        case .restOver: overlay = .restOver
        default: break
        }
    }

    /// Runs only while there is something to count. Once a second is enough: only whole minutes are shown.
    private func runClock() {
        let needed = isRunning && !isPaused
        if !needed {
            clock?.cancel()
            clock = nil
            return
        }
        guard clock == nil else { return }
        clock = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard !Task.isCancelled else { return }
                self?.tick()
            }
        }
    }

    private func handle(_ events: [StudySession.Event]) {
        for event in events {
            switch event {
            case .finishSentence:
                if !settings.finishSentence { sentenceEnded() }
            case .restStarts:
                overlay = .rest
                ring()
            case .restEnds:
                overlay = .restOver
                ring()
            case .sessionEnds:
                overlay = .done
                ring()
            }
        }
        if !events.isEmpty { updateSound() }
    }

    private func ring() {
        if settings.chime && isFront { player.chime() }
    }

    // MARK: State

    private func change(_ edit: (inout StudySession?) -> Void) {
        _ = changing { edit(&$0); return [] }
    }

    private func changing(_ edit: (inout StudySession?) -> [StudySession.Event]) -> [StudySession.Event] {
        let events = edit(&live)
        // `tick` runs every second. Views and the disk only hear about it when something visible changed.
        if Self.visible(live) != Self.visible(session) || (live == nil) != (session == nil) {
            session = live
            settings.active = live
        }
        let minutes = live.flatMap { $0.phase == .done ? nil : $0.secondsLeft(now: Date()) }.map { ($0 + 59) / 60 }
        if minutesLeft != minutes { minutesLeft = minutes }
        runClock()
        keepAwake()
        return events
    }

    private static func visible(_ session: StudySession?) -> String {
        guard let session else { return "" }
        return "\(session.phase.rawValue) \(session.round) \(session.isPaused) \(session.plan) \(session.documentID?.uuidString ?? "")"
    }

    private func forget() {
        live = nil
        session = nil
        settings.active = nil
        minutesLeft = nil
        runClock()
        keepAwake()
    }

    private func keepAwake() {
        ScreenAwake.shared.keep(.session, isFront && isRunning && !isPaused && session?.phase != .restOver && settings.keepAwake)
    }
}

/// "Tell me when the time is up": one quiet local notification while the app is not on the screen. Off until it is switched
/// on, and only then the system asks for permission.
@MainActor
enum StudyNotice {
    private static let id = "lagom.study.time"

    /// Asks once. Returns false when the person, or the system settings, say no.
    static func allow() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func schedule(at date: Date, resting: Bool) {
        let seconds = date.timeIntervalSinceNow
        guard seconds > 1 else { return }
        let content = UNMutableNotificationContent()
        content.title = resting ? String(localized: "The break is over") : String(localized: "Time for a break")
        content.body = resting ? String(localized: "Your page is where you left it.") : String(localized: "Finish your sentence first, if you like.")
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    static func cancel() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }
}
