import XCTest
@testable import DRCore

final class StudySessionTests: XCTestCase {
    private let t0 = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private func at(_ seconds: Double) -> Date { t0.addingTimeInterval(seconds) }
    private func make(_ plan: StudyPlan = .short) -> StudySession { StudySession(plan: plan, documentID: nil, now: t0) }

    func testPresets() {
        XCTAssertEqual([StudyPlan.short, .classic, .long].map { [$0.readMinutes, $0.restMinutes, $0.rounds] },
                       [[10, 3, 2], [25, 5, 4], [50, 10, 2]])
        XCTAssertEqual(StudyPlan.chapter.rounds, 1)
    }

    func testAWholeSessionWithTheSentenceEndingInTime() {
        let id = UUID()
        var s = StudySession(plan: .short, documentID: id, now: t0)
        XCTAssertEqual(s.documentID, id)
        XCTAssertEqual(s.secondsLeft(now: t0), 600)
        XCTAssertEqual(s.phaseEnds, at(600))
        XCTAssertEqual(s.tick(now: at(599.5)), [])
        XCTAssertEqual(s.sentenceEnded(now: at(599.6)), [], "sentences before the time is up do nothing")
        XCTAssertEqual(s.tick(now: at(600)), [.finishSentence])
        XCTAssertEqual(s.phase, .finishing)
        XCTAssertEqual(s.secondsLeft(now: at(601)), 0)
        XCTAssertEqual(s.tick(now: at(601)), [], "asked only once")
        XCTAssertEqual(s.sentenceEnded(now: at(610)), [.restStarts])
        XCTAssertEqual(s.phase, .resting)
        XCTAssertEqual(s.minutesRead(now: at(700)), 10)
        XCTAssertEqual(s.secondsLeft(now: at(610)), 180)
        XCTAssertEqual(s.tick(now: at(790)), [.restEnds])
        XCTAssertEqual(s.phase, .restOver)
        XCTAssertNil(s.secondsLeft(now: at(790)))
        XCTAssertEqual(s.tick(now: at(900)), [], "nothing starts by itself")
        s.readOn(now: at(900))
        XCTAssertEqual(s.round, 2)
        XCTAssertEqual(s.phase, .reading)
        XCTAssertEqual(s.tick(now: at(1500)), [.finishSentence])
        XCTAssertEqual(s.sentenceEnded(now: at(1505)), [.sessionEnds], "no rest after the last round")
        XCTAssertEqual(s.phase, .done)
        XCTAssertEqual(s.minutesRead(now: at(9999)), 20)
        XCTAssertEqual(s.tick(now: at(99_999)), [])
    }

    func testASentenceEndingExactlyAtTheLimit() {
        var s = make()
        XCTAssertEqual(s.sentenceEnded(now: at(600)), [.restStarts])
        var t = make()
        _ = t.tick(now: at(600))
        XCTAssertEqual(t.sentenceEnded(now: at(660)), [.restStarts], "once, not twice")
        XCTAssertEqual(t.phase, .resting)
    }

    func testTheRestStartsAfterAMinuteWithoutASentence() {
        var s = make()
        _ = s.tick(now: at(600))
        XCTAssertEqual(s.tick(now: at(659)), [])
        XCTAssertEqual(s.tick(now: at(660)), [.restStarts])
        XCTAssertEqual(s.minutesRead(now: at(660)), 11)
        XCTAssertEqual(s.secondsLeft(now: at(660)), 180)
    }

    func testBackInTheMiddleOfTheRest() {
        var s = make()
        XCTAssertEqual(s.tick(now: at(720)), [.restStarts])
        XCTAssertEqual(s.secondsLeft(now: at(720)), 120, "the rest ran while away")
    }

    func testHoursInTheBackgroundStopAtTheEndOfTheRest() {
        var s = make(.classic)
        XCTAssertEqual(s.tick(now: at(2 * 3600)), [.restStarts, .restEnds])
        XCTAssertEqual(s.phase, .restOver)
        XCTAssertEqual(s.round, 1, "never past the next rest")
        XCTAssertEqual(s.minutesRead(now: at(2 * 3600)), 25)
    }

    func testLeftForMoreThanThreeHoursIsOver() {
        var s = make()
        XCTAssertEqual(s.tick(now: at(3 * 3600 + 1)), [.sessionEnds])
        XCTAssertEqual(s.phase, .done)
        XCTAssertEqual(s.minutesRead(now: at(3 * 3600 + 1)), 0, "nothing was seen being read")
        var r = make()
        _ = r.tick(now: at(720))
        XCTAssertEqual(r.tick(now: at(900)), [.restEnds])
        XCTAssertEqual(r.tick(now: at(840 + 3 * 3600)), [], "counted from the end of the rest, at 840")
        XCTAssertEqual(r.tick(now: at(841 + 3 * 3600)), [.sessionEnds])
        XCTAssertEqual(r.minutesRead(now: at(99_999)), 10, "away all through: counted to the planned end")
    }

    func testPauseFreezesTheTimeAndADayPausedEndsIt() {
        var s = make()
        s.pause(now: at(120))
        XCTAssertTrue(s.isPaused)
        XCTAssertNil(s.phaseEnds)
        XCTAssertEqual(s.tick(now: at(1000)), [])
        XCTAssertEqual(s.sentenceEnded(now: at(1000)), [])
        XCTAssertEqual(s.secondsLeft(now: at(1000)), 480)
        XCTAssertEqual(s.minutesRead(now: at(1000)), 2)
        s.resume(now: at(1000))
        XCTAssertEqual(s.secondsLeft(now: at(1000)), 480)
        XCTAssertEqual(s.tick(now: at(1480)), [.finishSentence])

        var day = make()
        day.pause(now: at(300))
        day.resume(now: at(86_400))
        XCTAssertTrue(day.isPaused, "too late to resume")
        XCTAssertEqual(day.tick(now: at(86_400)), [.sessionEnds])
        XCTAssertFalse(day.isPaused)
        XCTAssertEqual(day.minutesRead(now: at(90_000)), 5)
    }

    func testPauseInARestAndRightAfterTheTimeIsUp() {
        var s = make()
        _ = s.tick(now: at(660))
        s.pause(now: at(700))
        s.resume(now: at(1000))
        XCTAssertEqual(s.secondsLeft(now: at(1000)), 140)

        var late = make()
        late.pause(now: at(610))
        late.resume(now: at(900))
        XCTAssertEqual(late.tick(now: at(900)), [.finishSentence])
        XCTAssertEqual(late.tick(now: at(950)), [.restStarts])
    }

    func testClockSetBackKeepsWhatIsLeft() {
        var s = make()
        _ = s.tick(now: at(120))
        XCTAssertEqual(s.minutesRead(now: at(-3600)), 2, "before any call notices")
        XCTAssertEqual(s.tick(now: at(-3600)), [])
        XCTAssertEqual(s.secondsLeft(now: at(-3600)), 480)
        XCTAssertEqual(s.minutesRead(now: at(-3600)), 2)
        XCTAssertEqual(s.tick(now: at(-3600 + 480)), [.finishSentence])
    }

    func testClockSetForwardByADayEndsItAndByMinutesMovesOn() {
        var s = make()
        XCTAssertEqual(s.tick(now: at(90_000)), [.sessionEnds])
        var t = make()
        XCTAssertEqual(t.tick(now: at(630)), [.finishSentence])
    }

    func testReadOnSkipsTheRestAndDoesNothingElsewhere() {
        var s = make()
        s.readOn(now: at(5))
        XCTAssertEqual(s.round, 1)
        _ = s.tick(now: at(660))
        s.pause(now: at(670))
        s.readOn(now: at(680))
        XCTAssertEqual(s.round, 2)
        XCTAssertFalse(s.isPaused)
        XCTAssertEqual(s.secondsLeft(now: at(680)), 600)
        s.stop(now: at(700))
        s.readOn(now: at(701))
        XCTAssertEqual(s.phase, .done)
    }

    func testRestNow() {
        var s = make()
        XCTAssertEqual(s.restNow(now: at(120)), [.restStarts])
        XCTAssertEqual(s.minutesRead(now: at(500)), 2)
        XCTAssertEqual(s.restNow(now: at(130)), [], "already resting")
        s.readOn(now: at(140))
        XCTAssertEqual(s.restNow(now: at(200)), [.sessionEnds], "the last round has no rest")
        XCTAssertEqual(s.restNow(now: at(201)), [])

        var f = make()
        _ = f.tick(now: at(600))
        XCTAssertEqual(f.restNow(now: at(605)), [.restStarts], "the person taps when ready")
        var p = make()
        p.pause(now: at(60))
        XCTAssertEqual(p.restNow(now: at(600)), [.restStarts])
        XCTAssertFalse(p.isPaused)
        XCTAssertEqual(p.minutesRead(now: at(600)), 1)
    }

    func testChapterPlan() {
        var s = make(.chapter)
        XCTAssertNil(s.secondsLeft(now: at(60)))
        XCTAssertNil(s.phaseEnds)
        XCTAssertEqual(s.tick(now: at(3600)), [])
        XCTAssertEqual(s.sentenceEnded(now: at(3601)), [])
        XCTAssertEqual(s.chapterEnded(now: at(3660)), [.sessionEnds])
        XCTAssertEqual(s.minutesRead(now: at(3660)), 61)
        var timed = make()
        XCTAssertEqual(timed.chapterEnded(now: at(10)), [])
        XCTAssertEqual(timed.phase, .reading)
    }

    func testStopInEveryPhaseAndRoundTripInEveryPhase() throws {
        var reading = make()
        _ = reading.tick(now: at(1))
        var finishing = make()
        _ = finishing.tick(now: at(600))
        var resting = make()
        _ = resting.tick(now: at(660))
        var over = resting
        _ = over.tick(now: at(900))
        var paused = reading
        paused.pause(now: at(2))
        var done = reading
        done.stop(now: at(120))
        XCTAssertEqual([reading, finishing, resting, over, done].map(\.phase), [.reading, .finishing, .resting, .restOver, .done])
        XCTAssertEqual(done.minutesRead(now: at(5000)), 2)
        for s in [reading, finishing, resting, over, paused, done] {
            let back = try JSONDecoder().decode(StudySession.self, from: JSONEncoder().encode(s))
            XCTAssertEqual(back, s)
            var stopped = back
            stopped.stop(now: at(1000))
            XCTAssertEqual(stopped.phase, .done)
            XCTAssertFalse(stopped.isPaused)
            XCTAssertGreaterThanOrEqual(stopped.minutesRead(now: at(1000)), s.minutesRead(now: at(2)))
            XCTAssertEqual(stopped.tick(now: at(1001)), [])
        }
    }

    func testAbsurdPlans() {
        var s = make(StudyPlan(kind: .own, readMinutes: -5, restMinutes: -5, rounds: 0))
        XCTAssertEqual(s.plan.readMinutes, 1)
        XCTAssertEqual(s.plan.rounds, 1)
        XCTAssertEqual(s.tick(now: at(500)), [.sessionEnds])
        let big = make(StudyPlan(kind: .own, readMinutes: .max, restMinutes: .max, rounds: .max))
        XCTAssertEqual(big.secondsLeft(now: t0), 36_000)
        var noRest = make(StudyPlan(kind: .own, readMinutes: 5, restMinutes: 0, rounds: 2))
        XCTAssertEqual(noRest.restNow(now: at(10)), [.restStarts])
        XCTAssertEqual(noRest.tick(now: at(10)), [.restEnds])
    }

    func testRandomWalksKeepTheRules() {
        let allowed: [StudySession.Phase: Set<StudySession.Phase>] = [
            .reading: [.reading, .finishing, .resting, .restOver, .done],
            .finishing: [.finishing, .resting, .restOver, .done],
            .resting: [.resting, .restOver, .reading, .done],
            .restOver: [.restOver, .reading, .done],
            .done: [.done],
        ]
        var random = SeededRandom(seed: 11)
        for walk in 0..<1500 {
            let plan = [StudyPlan.short, .classic, .chapter, StudyPlan(kind: .own, readMinutes: 5, restMinutes: 1, rounds: 3)][walk % 4]
            var s = make(plan)
            var now = 0.0
            var minutes = 0
            for step in 0..<80 {
                let jumps: [Double] = [1, 30, 59, 60, 300, 600, 900, -100, -7200, 4000, 20_000]
                now += jumps[Int(random.next() % (random.unit() < 0.05 ? 11 : 8))]
                let before = (phase: s.phase, round: s.round)
                var events: [StudySession.Event] = []
                let action = random.next() % 12
                switch action {
                case 0: s.pause(now: at(now))
                case 1: s.resume(now: at(now))
                case 2: events = s.sentenceEnded(now: at(now))
                case 3: events = s.chapterEnded(now: at(now))
                case 4: s.readOn(now: at(now))
                case 5: events = s.restNow(now: at(now))
                case 6 where random.unit() < 0.2: s.stop(now: at(now))
                case 7:
                    s = try! JSONDecoder().decode(StudySession.self, from: JSONEncoder().encode(s))
                    events = s.tick(now: at(now))
                default: events = s.tick(now: at(now))
                }
                let note = "walk \(walk) step \(step) action \(action) \(before.phase) -> \(s.phase)"
                XCTAssertTrue(allowed[before.phase]!.contains(s.phase), note)
                XCTAssertTrue(s.round >= before.round && s.round <= s.plan.rounds, note)
                XCTAssertFalse(s.isPaused && (s.phase == .done || s.phase == .restOver), note)
                XCTAssertEqual(events.filter { $0 == .sessionEnds }.count, before.phase != .done && s.phase == .done && !events.isEmpty ? 1 : 0, note)
                XCTAssertGreaterThanOrEqual(s.minutesRead(now: at(now)), minutes, note)
                minutes = s.minutesRead(now: at(now))
                XCTAssertGreaterThanOrEqual(s.secondsLeft(now: at(now)) ?? 0, 0, note)
            }
        }
    }
}
