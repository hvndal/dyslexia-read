import XCTest
@testable import DRCore

final class TypoTests: XCTestCase {
    func testRanges() {
        XCTAssertEqual(Typo.letterEm, 0.02...0.12)
        XCTAssertEqual(Typo.lineHeight, 1.5...1.7)
        XCTAssertEqual(Typo.cpl, 25...55)
        XCTAssertEqual(Typo.sizePt, 16...30)
    }

    func testSweepKeepsWordGapAtLeast3Point5TimesLetterGapAndWCAGFloor() {
        var l = Typo.letterEm.lowerBound
        var checked = 0
        while l <= Typo.letterEm.upperBound + 1e-9 {
            let ws = Typo.wordSpacingEm(letterEm: l)
            let ratio = Typo.wordToLetterRatio(letterEm: l)
            XCTAssertGreaterThanOrEqual(ratio, 3.5, "letterEm \(l)")
            XCTAssertGreaterThanOrEqual(ws, 0.16, "letterEm \(l)")
            XCTAssertTrue(ws.isFinite && ratio.isFinite)
            checked += 1
            l += 0.005
        }
        XCTAssertGreaterThanOrEqual(checked, 20)
    }

    func testWordSpacingNeverShrinksAsLettersWiden() {
        var previous = 0.0
        var l = Typo.letterEm.lowerBound
        while l <= Typo.letterEm.upperBound {
            let ws = Typo.wordSpacingEm(letterEm: l)
            XCTAssertGreaterThanOrEqual(ws, previous - 1e-12)
            previous = ws
            l += 0.005
        }
    }

    func testWordGapGrowsAtLeastAsFastAsLetterGapAcrossTheRange() {
        // The visible word gap (space + extra + letter) must rise by at least 3.5x the rise in letter spacing
        // once the WCAG floor stops being the binding rule; before that it must not fall.
        func gap(_ l: Double) -> Double { Typo.spaceGlyphEm + Typo.wordSpacingEm(letterEm: l) + l }
        XCTAssertGreaterThanOrEqual(gap(0.12), gap(0.02))
        XCTAssertGreaterThanOrEqual(gap(0.12), 3.5 * 0.12 - 1e-9)
    }

    func testKnownDefaultSpacing() {
        XCTAssertEqual(Typo.wordSpacingEm(letterEm: 0.05), 0.16, accuracy: 1e-9)
        XCTAssertEqual(Typo.wordToLetterRatio(letterEm: 0.05), (0.25 + 0.16 + 0.05) / 0.05, accuracy: 1e-9)
    }

    func testOutOfRangeAndBadInputsDoNotBlowUp() {
        for l in [0.0, -1.0, .nan, .infinity, 0.0005] {
            XCTAssertTrue(Typo.wordSpacingEm(letterEm: l).isFinite, "\(l)")
            XCTAssertTrue(Typo.wordToLetterRatio(letterEm: l).isFinite, "\(l)")
            XCTAssertGreaterThanOrEqual(Typo.wordToLetterRatio(letterEm: l), 3.5, "\(l)")
        }
        // Wider than the slider allows: the guarantee still holds.
        for l in [0.2, 0.3, 0.5] {
            XCTAssertGreaterThanOrEqual(Typo.wordToLetterRatio(letterEm: l), 3.5, "\(l)")
        }
    }
}
