import XCTest
@testable import DRCore

final class ReadingPaceTests: XCTestCase {
    func testStartsAt150AndLearnsSlowly() {
        var p = ReadingPace()
        XCTAssertEqual(p.wordsPerMinute, 150)
        XCTAssertTrue(p.record(words: 100, seconds: 30))       // 200
        XCTAssertEqual(p.wordsPerMinute, 155, accuracy: 0.001)
        for _ in 0..<200 { p.record(words: 100, seconds: 30) }
        XCTAssertEqual(p.wordsPerMinute, 200, accuracy: 0.1)
    }

    func testSkippingAndWalkingAwayAreIgnored() {
        var p = ReadingPace()
        for (w, s) in [(0, 30.0), (-5, 30), (100, -30), (100, 0), (100, 1.9), (100, 301), (100, .nan), (100, .infinity),
                       (500, 3), (1, 200), (Int.max, 10)] {
            XCTAssertFalse(p.record(words: w, seconds: s), "\(w) \(s)")
        }
        XCTAssertEqual(p.wordsPerMinute, 150)
    }

    func testStaysInRange() {
        var p = ReadingPace()
        for _ in 0..<500 { p.record(words: 1000, seconds: 100) }   // 600
        XCTAssertEqual(p.wordsPerMinute, 400, accuracy: 0.001)
        for _ in 0..<500 { p.record(words: 150, seconds: 250) }    // 36
        XCTAssertEqual(p.wordsPerMinute, 60, accuracy: 0.001)
    }

    func testMinutes() {
        let p = ReadingPace()
        XCTAssertEqual(p.minutes(for: 0), 1)
        XCTAssertEqual(p.minutes(for: 1), 1)
        XCTAssertEqual(p.minutes(for: -100), 1)
        XCTAssertEqual(p.minutes(for: 1500), 10)
        XCTAssertGreaterThan(p.minutes(for: .max), 0)
    }

    func testSaveLoadAndDamagedData() throws {
        let d = UserDefaults(suiteName: "pace-\(UUID().uuidString)")!
        XCTAssertEqual(ReadingPace.load(d), ReadingPace())
        var p = ReadingPace()
        p.record(words: 100, seconds: 20)
        p.save(d)
        XCTAssertEqual(ReadingPace.load(d), p)
        for (json, wpm) in [(#"{"wordsPerMinute":9000}"#, 400.0), (#"{"wordsPerMinute":-1}"#, 60), (#"{"wordsPerMinute":"x"}"#, 150), ("[]", 150)] {
            XCTAssertEqual(try JSONDecoder().decode(ReadingPace.self, from: Data(json.utf8)).wordsPerMinute, wpm, json)
        }
    }
}
