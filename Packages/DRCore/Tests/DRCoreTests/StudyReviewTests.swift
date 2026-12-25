import XCTest
@testable import DRCore

/// Faults found when the study part was checked.
final class StudyReviewTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    /// A damaged file with a huge round number used to overflow in `readOn`.
    func testDamagedRoundNumberCannotCrash() throws {
        var s = StudySession(plan: .classic, documentID: nil, now: t0)
        _ = s.restNow(now: t0 + 60)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(s)) as? [String: Any])
        for (stored, expected) in [(Int.max, 4), (-5, 1)] {
            json["round"] = stored
            var back = try JSONDecoder().decode(StudySession.self, from: JSONSerialization.data(withJSONObject: json))
            XCTAssertEqual(back.round, expected)
            back.readOn(now: t0 + 90)
            XCTAssertLessThanOrEqual(back.round, back.plan.rounds)
        }
    }

    /// `restNow` during a paused rest used to start the rest running again.
    func testRestNowLeavesAPausedRestAlone() {
        var s = StudySession(plan: .classic, documentID: nil, now: t0)
        _ = s.restNow(now: t0 + 60)
        s.pause(now: t0 + 70)
        XCTAssertEqual(s.restNow(now: t0 + 100), [])
        XCTAssertTrue(s.isPaused)
        XCTAssertEqual(s.secondsLeft(now: t0 + 100), 290)
    }

    /// "Deixamos ele" is spoken Brazilian, not written Portuguese.
    func testPortugueseObjectPronoun() {
        XCTAssertFalse(LocalizedContent.compareTexts(for: "pt-BR").joined().contains("deixamos ele"))
    }
}
