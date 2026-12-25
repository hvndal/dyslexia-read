import Foundation

/// One study session (CONTRACT-R5 section 2.7): a small state machine that stores end times, never "seconds left",
/// so it survives the app being closed. The caller passes the time; nothing here reads the clock or runs a timer.
public struct StudySession: Codable, Equatable, Sendable {
    public enum Phase: String, Codable, Sendable {
        case reading
        /// The reading time is up and the sentence being read is allowed to end.
        case finishing
        case resting
        /// The rest is over; nothing starts until the person says so.
        case restOver
        case done
    }

    public enum Event: Equatable, Sendable {
        case finishSentence, restStarts, restEnds, sessionEnds
    }

    /// Longest wait for a sentence to end before the rest starts anyway.
    public static let finishingLimit: TimeInterval = 60
    /// A session nobody touched for longer than this is over.
    public static let abandonedAfter: TimeInterval = 3 * 60 * 60

    public private(set) var plan: StudyPlan
    public private(set) var phase: Phase
    /// 1-based, never above `plan.rounds`.
    public private(set) var round: Int
    public private(set) var documentID: UUID?
    public private(set) var isPaused: Bool

    /// Latest time any call brought. An earlier time later on means the clock was set back.
    private var seen: Date
    /// Last sign of life, for `abandonedAfter`.
    private var touched: Date
    /// Start of this round's reading, moved forward by pauses.
    private var roundStart: Date
    /// End of this round's reading; nil for "to the end of the chapter".
    private var readEnd: Date?
    private var restEnd: Date?
    private var pausedAt: Date?
    /// Seconds read in the rounds already closed.
    private var banked: TimeInterval

    public init(plan: StudyPlan, documentID: UUID?, now: Date) {
        self.plan = plan.sanitized()
        self.documentID = documentID
        phase = .reading
        round = 1
        isPaused = false
        seen = now
        touched = now
        roundStart = now
        readEnd = nil
        restEnd = nil
        pausedAt = nil
        banked = 0
        readEnd = end(ofReadingFrom: now)
    }

    /// A stored session with numbers no session can have (a damaged file) is pulled into range, so that no later call
    /// overflows. A missing or unreadable field still fails the decode, and `StudySettings` then drops the session.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        plan = try c.decode(StudyPlan.self, forKey: .plan).sanitized()
        phase = try c.decode(Phase.self, forKey: .phase)
        round = min(max(try c.decode(Int.self, forKey: .round), 1), plan.rounds)
        documentID = try c.decodeIfPresent(UUID.self, forKey: .documentID)
        isPaused = try c.decode(Bool.self, forKey: .isPaused)
        seen = try c.decode(Date.self, forKey: .seen)
        touched = try c.decode(Date.self, forKey: .touched)
        roundStart = try c.decode(Date.self, forKey: .roundStart)
        readEnd = try c.decodeIfPresent(Date.self, forKey: .readEnd)
        restEnd = try c.decodeIfPresent(Date.self, forKey: .restEnd)
        pausedAt = try c.decodeIfPresent(Date.self, forKey: .pausedAt)
        banked = max(0, try c.decode(Double.self, forKey: .banked))
    }

    /// Moves the session to `now`. After a long time away it goes at most to `restOver` (the next round never starts by
    /// itself). The last event returned matches the phase the session is in now.
    public mutating func tick(now: Date) -> [Event] {
        advance(now)
    }

    public mutating func pause(now: Date) {
        guard catchUp(now), !isPaused, phase == .reading || phase == .finishing || phase == .resting else { return }
        isPaused = true
        pausedAt = now
        touched = now
    }

    public mutating func resume(now: Date) {
        guard catchUp(now), isPaused else { return }
        unpause(now)
        touched = now
    }

    /// The voice reached the end of a sentence. Only matters once the reading time is up.
    public mutating func sentenceEnded(now: Date) -> [Event] {
        var events = advance(now)
        guard !isPaused else { return events }
        if phase == .finishing {
            events.removeAll { $0 == .finishSentence }
            events.append(endRound(at: now, readUntil: now))
        }
        return events
    }

    /// The chapter is finished: ends the round of a `.chapter` session.
    public mutating func chapterEnded(now: Date) -> [Event] {
        var events = advance(now)
        guard plan.kind == .chapter, !isPaused, phase == .reading || phase == .finishing else { return events }
        events.append(endRound(at: now, readUntil: now))
        return events
    }

    /// Skips the rest, or starts the next round after it.
    public mutating func readOn(now: Date) {
        guard catchUp(now), phase == .resting || phase == .restOver else { return }
        isPaused = false
        pausedAt = nil
        round = min(round + 1, plan.rounds)
        phase = .reading
        restEnd = nil
        roundStart = seen
        readEnd = end(ofReadingFrom: seen)
        touched = seen
    }

    /// Takes the break now. In the last round there is no rest after it, so this ends the session.
    public mutating func restNow(now: Date) -> [Event] {
        guard catchUp(now) else { return advance(now) }
        // During a rest there is no break to take, and a paused rest stays paused.
        guard phase == .reading || phase == .finishing else { return advance(now) }
        if isPaused { unpause(now) }
        var events = advance(now)
        guard phase == .reading || phase == .finishing else { return events }
        events.removeAll { $0 == .finishSentence }
        events.append(endRound(at: seen, readUntil: seen))
        return events
    }

    public mutating func stop(now: Date) {
        guard phase != .done else { return }
        if catchUp(now), phase == .reading || phase == .finishing {
            banked += elapsed(until: pausedAt ?? seen)
        } else if phase == .reading || phase == .finishing {
            banked += elapsed(until: pausedAt ?? touched)
        }
        finish()
    }

    /// Seconds left of the reading or the rest. 0 while a sentence finishes; nil when there is no time to count.
    public func secondsLeft(now: Date) -> Int? {
        let t = pausedAt ?? max(now, seen)
        switch phase {
        case .reading: return readEnd.map { Self.whole(($0.timeIntervalSince(t)).rounded(.up)) }
        case .finishing: return 0
        case .resting: return restEnd.map { Self.whole(($0.timeIntervalSince(t)).rounded(.up)) }
        case .restOver, .done: return nil
        }
    }

    /// Whole minutes of reading so far, without rests and pauses. It can fall in one case: once the session has been
    /// left longer than `abandonedAfter`, only the reading up to the last sign of life counts.
    public func minutesRead(now: Date) -> Int {
        var seconds = banked
        if phase == .reading || phase == .finishing {
            let t = isAbandoned(at: now) ? touched : max(now, seen)
            seconds += elapsed(until: pausedAt ?? t)
        }
        return Self.whole(seconds / 60)
    }

    /// When the running reading or rest ends, for a notification; nil when nothing is counting down.
    public var phaseEnds: Date? {
        if isPaused { return nil }
        switch phase {
        case .reading: return readEnd
        case .resting: return restEnd
        case .finishing, .restOver, .done: return nil
        }
    }

    // MARK: Inside

    private static func whole(_ v: Double) -> Int {
        v.isFinite ? Int(min(max(v, 0), 1e9)) : 0
    }

    private func end(ofReadingFrom start: Date) -> Date? {
        plan.kind == .chapter ? nil : start.addingTimeInterval(Double(plan.readMinutes) * 60)
    }

    /// Reading seconds of this round up to `t`, never past the longest the round can last.
    private func elapsed(until t: Date) -> TimeInterval {
        var stop = t
        if let readEnd {
            stop = min(stop, phase == .finishing ? readEnd.addingTimeInterval(Self.finishingLimit) : readEnd)
        }
        return max(0, stop.timeIntervalSince(roundStart))
    }

    private func isAbandoned(at now: Date) -> Bool {
        phase != .done && now.timeIntervalSince(touched) > Self.abandonedAfter
    }

    /// Handles a clock set back by moving every stored time with it, so what is left stays what it was. False when the
    /// session is done or was left too long; `advance` then ends it.
    private mutating func catchUp(_ now: Date) -> Bool {
        let back = now.timeIntervalSince(seen)
        if back < 0 {
            touched = touched.addingTimeInterval(back)
            roundStart = roundStart.addingTimeInterval(back)
            readEnd = readEnd?.addingTimeInterval(back)
            restEnd = restEnd?.addingTimeInterval(back)
            pausedAt = pausedAt?.addingTimeInterval(back)
        }
        seen = now
        guard phase != .done, !isAbandoned(at: now) else { return false }
        // While something is counting down, any call is a sign of life. A pause and a finished rest are not.
        if !isPaused && phase != .restOver { touched = now }
        return true
    }

    private mutating func advance(_ now: Date) -> [Event] {
        if !catchUp(now) {
            guard phase != .done else { return [] }
            if phase == .reading || phase == .finishing { banked += elapsed(until: pausedAt ?? touched) }
            finish()
            return [.sessionEnds]
        }
        if isPaused { return [] }
        var events: [Event] = []
        if phase == .reading, let readEnd, now >= readEnd {
            if now >= readEnd.addingTimeInterval(Self.finishingLimit) {
                // Away all through the sentence: go straight on, as if the limit had passed on time.
                events.append(endRound(at: readEnd.addingTimeInterval(Self.finishingLimit), readUntil: readEnd))
            } else {
                phase = .finishing
                events.append(.finishSentence)
            }
        }
        if phase == .finishing, let readEnd {
            let limit = readEnd.addingTimeInterval(Self.finishingLimit)
            if now >= limit { events.append(endRound(at: limit, readUntil: limit)) }
        }
        if phase == .resting, let restEnd, now >= restEnd {
            phase = .restOver
            self.restEnd = nil
            touched = restEnd
            events.append(.restEnds)
        }
        return events
    }

    private mutating func endRound(at time: Date, readUntil: Date) -> Event {
        banked += elapsed(until: readUntil)
        readEnd = nil
        if round >= plan.rounds {
            finish()
            return .sessionEnds
        }
        phase = .resting
        restEnd = time.addingTimeInterval(Double(plan.restMinutes) * 60)
        return .restStarts
    }

    private mutating func unpause(_ now: Date) {
        if let pausedAt {
            let gap = max(0, now.timeIntervalSince(pausedAt))
            roundStart = roundStart.addingTimeInterval(gap)
            readEnd = readEnd?.addingTimeInterval(gap)
            restEnd = restEnd?.addingTimeInterval(gap)
        }
        pausedAt = nil
        isPaused = false
    }

    private mutating func finish() {
        phase = .done
        isPaused = false
        pausedAt = nil
        readEnd = nil
        restEnd = nil
    }
}
