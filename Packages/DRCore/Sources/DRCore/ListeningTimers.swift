import Foundation

/// What `ListeningTimers.tick` wants the app to do right now.
public struct ListeningEvents: OptionSet, Equatable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    /// Show the gentle "time for a break" note once. Never set while listening.
    public static let showTiredNudge = ListeningEvents(rawValue: 1 << 0)
    /// Stop speaking now (the sleep timer ran out).
    public static let sleepNow = ListeningEvents(rawValue: 1 << 1)
}

/// Pure logic for the tired nudge (reading) and the sleep timer (listening). A value type with no clock of its
/// own: the caller passes `now` on every tick (once a second or once every few seconds is plenty).
///
/// Rules:
/// - **Tired nudge.** Counts a continuous reading stretch. Fires once per stretch after `tiredNudgeMinutes`.
///   Never fires while listening. A stretch ends after a pause (no reading) longer than `ListeningTimers.pauseLimit`
///   (2 minutes), or when listening starts. The next reading then begins a new stretch.
/// - **Sleep timer.** Counts wall-clock time from the first listening tick. Fires `sleepNow` once when it runs out.
///   A short pause in listening (up to 2 minutes) does not restart it; a longer one does. Once it has fired, the
///   first tick that is not listening re-arms it, so pressing play again starts a fresh timer.
/// - 0 minutes (or less) turns a timer off. If the clock jumps backwards the running timer starts over.
public struct ListeningTimers: Equatable, Sendable {
    public typealias Events = ListeningEvents

    /// A gap longer than this ends a stretch or a listening session.
    public static let pauseLimit: TimeInterval = 120

    public private(set) var tiredNudgeMinutes: Int
    public private(set) var sleepTimerMinutes: Int

    private var stretchStart: Date?
    private var lastReading: Date?
    private var nudgeFired = false

    private var listenStart: Date?
    private var lastListening: Date?
    private var sleepFired = false

    public init(tiredNudgeMinutes: Int, sleepTimerMinutes: Int) {
        self.tiredNudgeMinutes = max(0, tiredNudgeMinutes)
        self.sleepTimerMinutes = max(0, sleepTimerMinutes)
    }

    /// Changes the limits (for example after the user edits Settings). A changed value restarts that timer.
    public mutating func configure(tiredNudgeMinutes: Int, sleepTimerMinutes: Int) {
        let n = max(0, tiredNudgeMinutes), s = max(0, sleepTimerMinutes)
        if n != self.tiredNudgeMinutes { resetReading(); self.tiredNudgeMinutes = n }
        if s != self.sleepTimerMinutes { resetListening(); self.sleepTimerMinutes = s }
    }

    /// Forgets all progress (for example when the reader closes).
    public mutating func reset() {
        resetReading()
        resetListening()
    }

    /// Seconds left on the sleep timer, or nil when it is off or not running.
    public func sleepRemaining(now: Date) -> TimeInterval? {
        guard sleepTimerMinutes > 0, let start = listenStart, !sleepFired else { return nil }
        return max(0, Double(sleepTimerMinutes) * 60 - now.timeIntervalSince(start))
    }

    /// Feed the current state. `reading` means the reader is open and the user is on the page.
    /// `listening` means speech is playing. If both are true, listening wins.
    public mutating func tick(now: Date, reading: Bool, listening: Bool) -> Events {
        var events: Events = []

        if listening {
            // Listening ends any reading stretch: the nudge starts over after listening.
            resetReading()
            if let last = lastListening, (now < last || now.timeIntervalSince(last) > Self.pauseLimit) {
                resetListening()
            }
            if listenStart == nil { listenStart = now }
            lastListening = now
            if sleepTimerMinutes > 0, !sleepFired, let start = listenStart,
               now.timeIntervalSince(start) >= Double(sleepTimerMinutes) * 60 {
                sleepFired = true
                events.insert(.sleepNow)
            }
            return events
        }

        // Not listening. A fired timer is spent, and a long enough gap since the last listening tick ends the session.
        if sleepFired { resetListening() }
        if let last = lastListening, (now < last || now.timeIntervalSince(last) > Self.pauseLimit) {
            resetListening()
        }

        guard reading else {
            if let last = lastReading, (now < last || now.timeIntervalSince(last) > Self.pauseLimit) {
                resetReading()
            }
            return events
        }

        if let last = lastReading, (now < last || now.timeIntervalSince(last) > Self.pauseLimit) {
            resetReading()
        }
        if stretchStart == nil { stretchStart = now }
        lastReading = now
        if tiredNudgeMinutes > 0, !nudgeFired, let start = stretchStart,
           now.timeIntervalSince(start) >= Double(tiredNudgeMinutes) * 60 {
            nudgeFired = true
            events.insert(.showTiredNudge)
        }
        return events
    }

    private mutating func resetReading() {
        stretchStart = nil
        lastReading = nil
        nudgeFired = false
    }

    private mutating func resetListening() {
        listenStart = nil
        lastListening = nil
        sleepFired = false
    }
}
