import XCTest
@testable import DRCore

final class StudySettingsTests: XCTestCase {
    func testDefaults() {
        let s = StudySettings()
        XCTAssertEqual(s.plan, .classic)
        XCTAssertEqual(s.volume, 0.3)
        XCTAssertEqual(s.sound, "")
        XCTAssertNil(s.studySound)
        XCTAssertTrue(s.quieterWhileListening && s.finishSentence && s.chime && s.keepAwake)
        XCTAssertFalse(s.notify)
        XCTAssertNil(s.active)
        XCTAssertNil(s.lastDocumentID)
    }

    func testSaveAndLoadWithARunningSession() {
        let d = UserDefaults(suiteName: "study-\(UUID().uuidString)")!
        XCTAssertEqual(StudySettings.load(d), StudySettings())
        var s = StudySettings()
        s.plan = .long; s.sound = "rain"; s.volume = 0.7; s.notify = true; s.lastDocumentID = UUID()
        s.active = StudySession(plan: .long, documentID: s.lastDocumentID, now: Date(timeIntervalSinceReferenceDate: 5))
        s.save(d)
        XCTAssertEqual(StudySettings.load(d), s)
        XCTAssertEqual(StudySettings.load(d).studySound, .rain)
    }

    func testDamagedAndAbsurdValues() throws {
        let json = #"{"plan":{"kind":"nope"},"volume":99,"own":{"kind":"short","readMinutes":900,"restMinutes":0,"rounds":-1},"#
            + #""chime":false,"active":{"phase":"x"},"sound":"thunder","later":1}"#
        let s = try JSONDecoder().decode(StudySettings.self, from: Data(json.utf8))
        XCTAssertEqual(s.plan, .classic)
        XCTAssertEqual(s.volume, 1)
        XCTAssertEqual(s.own, StudyPlan(kind: .own, readMinutes: 60, restMinutes: 1, rounds: 1))
        XCTAssertFalse(s.chime)
        XCTAssertNil(s.active)
        XCTAssertNil(s.studySound)
        var v = StudySettings()
        v.volume = .nan
        v.sanitize()
        XCTAssertEqual(v.volume, 0.3)
        v.volume = -1
        v.sanitize()
        XCTAssertEqual(v.volume, 0.1)
        for bad in ["[]", "3", "{}"] {
            XCTAssertEqual(try JSONDecoder().decode(StudySettings.self, from: Data(bad.utf8)), StudySettings())
        }
    }
}
