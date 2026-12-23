import XCTest
@testable import DRCore

final class ReaderSettingsR5Tests: XCTestCase {
    private func decode(_ json: String) throws -> ReaderSettings {
        try JSONDecoder().decode(ReaderSettings.self, from: Data(json.utf8))
    }

    func testAMissingKeyKeepsWhatTheOldVersionDid() throws {
        let s = try decode(#"{"themeId":"cream","onboarded":true}"#)
        XCTAssertEqual(s.layout, .pages)
        XCTAssertTrue(s.showPictures)
        XCTAssertTrue(s.softPictures)
        XCTAssertFalse(s.listenPictures)
        XCTAssertFalse(s.showTimeLeft)
        XCTAssertEqual(s.areaColors, .full)
        XCTAssertFalse(s.keepAwake)
    }

    func testFreshInstall() {
        let s = ReaderSettings.freshInstall
        XCTAssertEqual(s.layout, .pages)
        XCTAssertTrue(s.showPictures && s.softPictures && s.showTimeLeft && s.keepAwake)
        XCTAssertFalse(s.listenPictures)
        XCTAssertFalse(s.onboarded)
        XCTAssertEqual(s.areaColors, .full)
        var expected = ReaderSettings()
        expected.showTimeLeft = true
        expected.keepAwake = true
        XCTAssertEqual(s, expected)
    }

    func testRoundTripAndUnknownValues() throws {
        var s = ReaderSettings()
        s.layout = .scroll; s.showPictures = false; s.softPictures = false; s.listenPictures = true
        s.showTimeLeft = true; s.areaColors = .off; s.keepAwake = true
        XCTAssertEqual(try JSONDecoder().decode(ReaderSettings.self, from: JSONEncoder().encode(s)), s)
        let bad = try decode(#"{"layout":"spiral","areaColors":7,"showPictures":"no","keepAwake":null,"sizePt":24}"#)
        XCTAssertEqual(bad.layout, .pages)
        XCTAssertEqual(bad.areaColors, .full)
        XCTAssertTrue(bad.showPictures)
        XCTAssertFalse(bad.keepAwake)
        XCTAssertEqual(bad.sizePt, 24, "one bad field takes nothing else with it")
    }

    func testPlainReaderLeavesTheNewSettingsAlone() {
        var s = ReaderSettings()
        s.layout = .scroll; s.areaColors = .soft
        let plain = s.settingPlain(true)
        XCTAssertEqual(plain.layout, .scroll)
        XCTAssertEqual(plain.areaColors, .soft)
        XCTAssertEqual(plain.settingPlain(false).layout, .scroll)
    }

    func testOnlyLightSensitiveTurnsGlassOffAndUsesPages() {
        var s = ReaderSettings()
        s.layout = .scroll; s.keepAwake = true; s.showPictures = false
        for p in Preset.all {
            let r = p.applied(to: s)
            XCTAssertEqual(r.glassChrome, p.id != "light", p.id)
            XCTAssertEqual(r.layout, p.id == "light" ? .pages : .scroll, p.id)
            XCTAssertTrue(r.keepAwake)
            XCTAssertFalse(r.showPictures)
            // What the app's "Selected" mark compares once it ignores the two.
            var again = p.applied(to: r)
            again.glassChrome = r.glassChrome; again.layout = r.layout
            XCTAssertEqual(again, r, p.id)
        }
    }
}
