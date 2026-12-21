import Foundation
import XCTest
@testable import DRCore

final class PlainReaderTests: XCTestCase {
    func testOnThenOffRestoresTheLook() {
        var s = ReaderSettings()
        s.themeId = "oat"
        s.letterEm = 0.09
        s.labBoldStarts = true
        s.sanitize()
        let plain = s.settingPlain(true)
        XCTAssertTrue(plain.isPlain)
        XCTAssertEqual(plain.fontId, "system")
        XCTAssertEqual(plain.ruler, .off)
        XCTAssertEqual(plain.sizePt, s.sizePt)
        XCTAssertEqual(plain.settingPlain(true), plain, "turning it on twice keeps the first backup")
        XCTAssertEqual(plain.settingPlain(false), s)
    }

    func testDarkStaysDarkAndSurvivesSaving() throws {
        var s = ReaderSettings()
        s.themeId = "warmDark"
        s.sanitize()
        let plain = s.settingPlain(true)
        XCTAssertTrue(plain.theme.dark)
        let data = try JSONEncoder().encode(plain)
        XCTAssertEqual(try JSONDecoder().decode(ReaderSettings.self, from: data), plain)
    }
}
