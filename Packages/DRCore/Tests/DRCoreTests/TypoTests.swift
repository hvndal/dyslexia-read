import XCTest
@testable import DRCore

final class TypoTests: XCTestCase {
    /// Every letter spacing from the lower to the upper end of the range in 0.005 em steps, by integer index so the
    /// upper end is hit exactly (adding 0.005 in a loop drifts and can skip it).
    private func sweep() -> [Double] {
        let lower = Typo.letterEm.lowerBound, upper = Typo.letterEm.upperBound
        let steps = Int(((upper - lower) / 0.005).rounded())
        return (0...steps).map { lower + Double($0) * 0.005 }
    }

    func testRanges() {
        // CONTRACT-R3 section 3 widened line height and line length; CONTRACT-R4 caps letter spacing at 0.18
        // and lets the text size reach 36.
        XCTAssertEqual(Typo.letterEm, 0.02...0.18)
        XCTAssertEqual(Typo.lineHeight, 1.5...1.8)
        XCTAssertEqual(Typo.cpl, 25...60)
        XCTAssertEqual(Typo.sizePt, 16...36)
        XCTAssertEqual(Typo.paragraphSpacing, 0.5...2.0)
    }

    func testSweepCoversTheWholeRangeIncludingBothEnds() {
        let values = sweep()
        XCTAssertEqual(values.count, 33, "0.02 ... 0.18 in 0.005 steps")
        XCTAssertEqual(values.first!, Typo.letterEm.lowerBound, accuracy: 1e-12)
        XCTAssertEqual(values.last!, Typo.letterEm.upperBound, accuracy: 1e-12)
    }

    func testSweepKeepsWordGapAtLeast3Point5TimesLetterGapAndWCAGFloor() {
        var checked = 0
        var reachedTheUpperEnd = false
        for l in sweep() {
            let ws = Typo.wordSpacingEm(letterEm: l)
            let ratio = Typo.wordToLetterRatio(letterEm: l)
            XCTAssertGreaterThanOrEqual(ratio, 3.5, "letterEm \(l)")
            XCTAssertGreaterThanOrEqual(ws, 0.16, "letterEm \(l)")
            XCTAssertTrue(ws.isFinite && ratio.isFinite)
            // The ratio is the visible word gap (space glyph + extra + letter gap) over the letter gap; recompute it here.
            let visibleGap = Typo.spaceGlyphEm + ws + l
            XCTAssertGreaterThanOrEqual(visibleGap, 3.5 * l - 1e-9, "letterEm \(l)")
            checked += 1
            if abs(l - Typo.letterEm.upperBound) < 1e-9 { reachedTheUpperEnd = true }
        }
        XCTAssertEqual(checked, 33)
        XCTAssertTrue(reachedTheUpperEnd, "the sweep must test the widest letter spacing the sliders allow")
    }

    func testSweepAlsoHoldsBetweenTheGridPoints() {
        // Finer than the 0.005 sweep, so a rounding quirk between two grid points cannot hide.
        var l = Typo.letterEm.lowerBound
        while l <= Typo.letterEm.upperBound + 1e-12 {
            XCTAssertGreaterThanOrEqual(Typo.wordToLetterRatio(letterEm: l), 3.5, "letterEm \(l)")
            XCTAssertGreaterThanOrEqual(Typo.wordSpacingEm(letterEm: l), 0.16, "letterEm \(l)")
            l += 0.0005
        }
    }

    func testWordSpacingNeverShrinksAsLettersWiden() {
        var previous = 0.0
        for l in sweep() {
            let ws = Typo.wordSpacingEm(letterEm: l)
            XCTAssertGreaterThanOrEqual(ws, previous - 1e-12, "letterEm \(l)")
            previous = ws
        }
    }

    func testWordGapGrowsAtLeastAsFastAsLetterGapAcrossTheRange() {
        // The visible word gap (space + extra + letter) never falls as letters widen, and once the WCAG floor stops
        // being the binding rule it rises by about 3.5 times the rise in letter spacing (the extra word spacing is
        // rounded up to 0.001 em, so allow that much slack per comparison).
        func gap(_ l: Double) -> Double { Typo.spaceGlyphEm + Typo.wordSpacingEm(letterEm: l) + l }
        let upper = Typo.letterEm.upperBound, lower = Typo.letterEm.lowerBound
        XCTAssertGreaterThanOrEqual(gap(upper), gap(lower))
        XCTAssertGreaterThanOrEqual(gap(upper), 3.5 * upper - 1e-9)
        var previous = gap(lower)
        for l in sweep().dropFirst() {
            XCTAssertGreaterThanOrEqual(gap(l), previous - 1e-12, "letterEm \(l)")
            previous = gap(l)
        }
        // Past the point where the floor stops binding (about 0.148 em) the gap tracks 3.5 times the letter gap.
        XCTAssertGreaterThanOrEqual(gap(0.20) - gap(0.15), 3.5 * 0.05 - 0.002)
        XCTAssertGreaterThanOrEqual(gap(0.20) - gap(0.17), 3.5 * 0.03 - 0.002)
    }

    func testWordSpacingAtTheWidestLetterSpacing() {
        // 3.5 x 0.20 em = 0.70 em visible gap = 0.25 space + 0.20 letter + 0.25 extra, plus a 0.04 em margin.
        XCTAssertEqual(Typo.wordSpacingEm(letterEm: 0.20), 0.29, accuracy: 0.002)
        XCTAssertEqual(Typo.wordToLetterRatio(letterEm: 0.20), (0.25 + 0.29 + 0.20) / 0.20, accuracy: 0.02)
        XCTAssertGreaterThanOrEqual(Typo.wordToLetterRatio(letterEm: 0.20), 3.5)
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
        // Wider than the sliders allow (0.20 is now inside the range): the guarantee still holds.
        for l in [0.25, 0.3, 0.5] {
            XCTAssertGreaterThan(l, Typo.letterEm.upperBound)
            XCTAssertGreaterThanOrEqual(Typo.wordToLetterRatio(letterEm: l), 3.5, "\(l)")
        }
    }
}
