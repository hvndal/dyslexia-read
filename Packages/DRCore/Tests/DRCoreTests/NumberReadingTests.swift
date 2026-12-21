import XCTest
@testable import DRCore

final class NumberReadingTests: XCTestCase {
    private func read(_ t: String, _ l: String = "en") -> NumberReading? { NumberReading.read(t, language: l) }

    func testWholeNumbersAreGroupedAndSpelled() {
        XCTAssertEqual(read("1250000")?.grouped, "1\u{202F}250\u{202F}000")
        XCTAssertEqual(read("42")?.words, "forty-two")
        XCTAssertEqual(read("(42),")?.grouped, "42")
        XCTAssertEqual(read("1984")?.grouped, "1984", "four plain digits are often a year")
        XCTAssertEqual(read("$1,250")?.grouped, "1\u{202F}250")
    }

    func testSeparatorsFollowTheLanguage() {
        XCTAssertEqual(read("1.250", "de")?.grouped, "1\u{202F}250")
        XCTAssertEqual(read("3,5", "de")?.grouped, "3,5")
        XCTAssertEqual(read("3.5")?.grouped, "3.5")
        XCTAssertNotNil(read("3.5")?.words.range(of: "five"))
    }

    func testClockTimes() {
        XCTAssertEqual(read("14:30")?.words, "fourteen : thirty")
        XCTAssertNil(read("25:00"))
        XCTAssertNil(read("3:5"))
    }

    func testThingsThatAreNotQuantitiesStayAsTheyAre() {
        for t in ["hello", "", "007", "1.2.3", "12/05/2026", "555-1234", "3rd", "1,25", "1234567890123", "a4", "٤٢"] {
            XCTAssertNil(read(t), t)
        }
    }
}
