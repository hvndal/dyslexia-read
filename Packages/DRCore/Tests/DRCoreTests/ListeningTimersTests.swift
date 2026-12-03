import XCTest
@testable import DRCore

final class ListeningTimersTests: XCTestCase {
    let t0 = Date(timeIntervalSinceReferenceDate: 1_000_000)
    func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }
    func min(_ m: Double) -> Double { m * 60 }

    /// Ticks every 30 s from `from` to `to` (seconds) and returns what fired, with the time of each event.
    @discardableResult
    func drive(_ t: inout ListeningTimers, _ from: Double, _ to: Double, reading: Bool = true, listening: Bool = false)
        -> [(Double, ListeningTimers.Events)] {
        var fired: [(Double, ListeningTimers.Events)] = []
        var s = from
        while s <= to {
            let e = t.tick(now: at(s), reading: reading, listening: listening)
            if !e.isEmpty { fired.append((s, e)) }
            s += 30
        }
        return fired
    }

    // MARK: Tired nudge

    func testNudgeFiresOnceAfterTheLimit() {
        var t = ListeningTimers(tiredNudgeMinutes: 10, sleepTimerMinutes: 0)
        let f = drive(&t, 0, min(60))
        XCTAssertEqual(f.count, 1)
        XCTAssertEqual(f[0].0, min(10))
        XCTAssertEqual(f[0].1, .showTiredNudge)
    }

    func testNudgeOffWhenZero() {
        var t = ListeningTimers(tiredNudgeMinutes: 0, sleepTimerMinutes: 0)
        XCTAssertTrue(drive(&t, 0, min(120)).isEmpty)
        var neg = ListeningTimers(tiredNudgeMinutes: -5, sleepTimerMinutes: -1)
        XCTAssertEqual(neg.tiredNudgeMinutes, 0)
        XCTAssertEqual(neg.sleepTimerMinutes, 0)
        XCTAssertTrue(drive(&neg, 0, min(60)).isEmpty)
    }

    func testShortPauseKeepsTheStretch() {
        var t = ListeningTimers(tiredNudgeMinutes: 10, sleepTimerMinutes: 0)
        drive(&t, 0, min(5))
        drive(&t, min(5) + 30, min(5) + 90, reading: false)        // 90 s away
        let f = drive(&t, min(5) + 120, min(15))
        XCTAssertEqual(f.first?.0, min(10))
    }

    func testPauseOverTwoMinutesStartsANewStretch() {
        var t = ListeningTimers(tiredNudgeMinutes: 10, sleepTimerMinutes: 0)
        drive(&t, 0, min(8))
        drive(&t, min(8) + 30, min(8) + 150, reading: false)       // 2.5 minutes away
        let f = drive(&t, min(8) + 180, min(30))
        XCTAssertEqual(f.count, 1)
        XCTAssertEqual(f[0].0, min(8) + 180 + min(10), "a fresh stretch from the return")
    }

    func testFiresAgainOnTheNextStretch() {
        var t = ListeningTimers(tiredNudgeMinutes: 10, sleepTimerMinutes: 0)
        XCTAssertEqual(drive(&t, 0, min(10)).count, 1)
        drive(&t, min(10) + 30, min(13), reading: false)           // 3 minute break
        let f = drive(&t, min(13) + 30, min(40))
        XCTAssertEqual(f.count, 1)
        XCTAssertEqual(f[0].0, min(13) + 30 + min(10))
    }

    func testNeverFiresWhileListening() {
        var t = ListeningTimers(tiredNudgeMinutes: 10, sleepTimerMinutes: 0)
        XCTAssertTrue(drive(&t, 0, min(90), reading: true, listening: true).isEmpty)
    }

    func testListeningResetsTheStretch() {
        var t = ListeningTimers(tiredNudgeMinutes: 10, sleepTimerMinutes: 0)
        drive(&t, 0, min(9))
        drive(&t, min(9) + 30, min(9) + 60, reading: true, listening: true)   // listening begins
        let f = drive(&t, min(9) + 90, min(30))                               // fresh stretch from 9:30
        XCTAssertEqual(f.count, 1)
        XCTAssertEqual(f[0].0, min(9) + 90 + min(10))
    }

    func testNudgeNeedsReading() {
        var t = ListeningTimers(tiredNudgeMinutes: 10, sleepTimerMinutes: 0)
        XCTAssertTrue(drive(&t, 0, min(60), reading: false).isEmpty)
    }

    func testSparseTicksCountAsPauses() {
        var t = ListeningTimers(tiredNudgeMinutes: 10, sleepTimerMinutes: 0)
        _ = t.tick(now: at(0), reading: true, listening: false)
        XCTAssertEqual(t.tick(now: at(min(10)), reading: true, listening: false), [], "10 minutes of silence is a pause")
    }

    // MARK: Sleep timer

    func testSleepFiresOnceWhileListening() {
        var t = ListeningTimers(tiredNudgeMinutes: 0, sleepTimerMinutes: 15)
        let f = drive(&t, 0, min(60), reading: true, listening: true)
        XCTAssertEqual(f.count, 1)
        XCTAssertEqual(f[0].0, min(15))
        XCTAssertEqual(f[0].1, .sleepNow)
    }

    func testSleepIgnoredWhenReadingOnly() {
        var t = ListeningTimers(tiredNudgeMinutes: 0, sleepTimerMinutes: 10)
        XCTAssertTrue(drive(&t, 0, min(60)).isEmpty)
    }

    func testSleepOffWhenZero() {
        var t = ListeningTimers(tiredNudgeMinutes: 0, sleepTimerMinutes: 0)
        XCTAssertTrue(drive(&t, 0, min(120), reading: true, listening: true).isEmpty)
        XCTAssertNil(t.sleepRemaining(now: at(min(120))))
    }

    func testShortListeningPauseKeepsTheSleepTimer() {
        var t = ListeningTimers(tiredNudgeMinutes: 0, sleepTimerMinutes: 10)
        drive(&t, 0, min(5), reading: true, listening: true)
        drive(&t, min(5) + 30, min(5) + 60, reading: true, listening: false)
        let f = drive(&t, min(5) + 90, min(20), reading: true, listening: true)
        XCTAssertEqual(f.first?.0, min(10))
    }

    func testLongListeningPauseRestartsTheSleepTimer() {
        var t = ListeningTimers(tiredNudgeMinutes: 0, sleepTimerMinutes: 10)
        drive(&t, 0, min(5), reading: true, listening: true)
        drive(&t, min(5) + 30, min(5) + 240, reading: true, listening: false)
        let f = drive(&t, min(5) + 270, min(40), reading: true, listening: true)
        XCTAssertEqual(f.count, 1)
        XCTAssertEqual(f[0].0, min(5) + 270 + min(10))
    }

    func testPressingPlayAgainAfterSleepStartsAFreshTimer() {
        var t = ListeningTimers(tiredNudgeMinutes: 0, sleepTimerMinutes: 10)
        XCTAssertEqual(drive(&t, 0, min(10), reading: true, listening: true).count, 1)
        drive(&t, min(10) + 30, min(10) + 30, reading: true, listening: false)   // speech stopped
        let f = drive(&t, min(10) + 60, min(40), reading: true, listening: true)
        XCTAssertEqual(f.count, 1)
        XCTAssertEqual(f[0].0, min(10) + 60 + min(10))
    }

    func testSleepRemaining() {
        var t = ListeningTimers(tiredNudgeMinutes: 0, sleepTimerMinutes: 10)
        XCTAssertNil(t.sleepRemaining(now: at(0)))
        _ = t.tick(now: at(0), reading: false, listening: true)
        XCTAssertEqual(t.sleepRemaining(now: at(min(4)))!, 360, accuracy: 0.001)
        XCTAssertEqual(t.sleepRemaining(now: at(min(40)))!, 0, accuracy: 0.001)
    }

    func testListeningWinsOverReading() {
        var t = ListeningTimers(tiredNudgeMinutes: 10, sleepTimerMinutes: 10)
        let f = drive(&t, 0, min(30), reading: true, listening: true)
        XCTAssertEqual(f.map { $0.1 }, [.sleepNow])
    }

    // MARK: Misc

    func testClockGoingBackwardsRestarts() {
        var t = ListeningTimers(tiredNudgeMinutes: 10, sleepTimerMinutes: 0)
        drive(&t, min(100), min(109))
        let f = drive(&t, min(50), min(80))                    // clock jumped back: new stretch from 50:00
        XCTAssertEqual(f.first?.0, min(60))
    }

    func testConfigureRestartsOnlyChangedTimer() {
        var t = ListeningTimers(tiredNudgeMinutes: 10, sleepTimerMinutes: 10)
        drive(&t, 0, min(5))
        t.configure(tiredNudgeMinutes: 10, sleepTimerMinutes: 30)              // nudge unchanged: keeps its stretch
        XCTAssertEqual(drive(&t, min(5) + 30, min(11)).first?.0, min(10))
        t.configure(tiredNudgeMinutes: 20, sleepTimerMinutes: 30)              // nudge changed: restarts
        XCTAssertTrue(drive(&t, min(11) + 30, min(30)).isEmpty)
        XCTAssertEqual(drive(&t, min(30) + 30, min(40)).first?.0, min(11) + 30 + min(20))
    }

    func testResetForgetsEverything() {
        var t = ListeningTimers(tiredNudgeMinutes: 10, sleepTimerMinutes: 10)
        drive(&t, 0, min(9))
        t.reset()
        XCTAssertEqual(drive(&t, min(9) + 30, min(25)).first?.0, min(9) + 30 + min(10), "stretch restarted at reset")
    }

    func testEventsOptionSet() {
        let both: ListeningTimers.Events = [.showTiredNudge, .sleepNow]
        XCTAssertTrue(both.contains(.sleepNow))
        XCTAssertTrue(ListeningTimers.Events().isEmpty)
    }
}
