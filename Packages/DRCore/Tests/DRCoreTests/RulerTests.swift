import XCTest
@testable import DRCore

final class RulerTests: XCTestCase {
    private let theme = Theme.cream
    private let lines = [
        LineBox(top: 0, height: 30, firstWord: 0),
        LineBox(top: 30, height: 30, firstWord: 6),
        LineBox(top: 60, height: 30, firstWord: 12),
        LineBox(top: 90, height: 30, firstWord: 18),
    ]
    private let page = 200.0

    private func boxes(_ mode: RulerMode, active: Int = 1, dim: Double = 0.35, theme t: Theme? = nil) -> [RulerBox] {
        Ruler.boxes(mode: mode, theme: t ?? theme, lines: lines, active: active, pageHeight: page, dim: dim)
    }

    func testOffAndNoLinesReturnNothing() {
        XCTAssertEqual(boxes(.off), [])
        for m in RulerMode.allCases {
            XCTAssertEqual(Ruler.boxes(mode: m, theme: theme, lines: [], active: 0, pageHeight: page, dim: 0.3), [], "\(m)")
        }
    }

    func testGreyBarIsOneBoxBehindTheText() {
        let b = boxes(.grey, active: 2)
        XCTAssertEqual(b.count, 1)
        XCTAssertEqual(b[0].kind, .bar)
        XCTAssertTrue(b[0].behindText)
        XCTAssertEqual(b[0].top, 60)
        XCTAssertEqual(b[0].height, 30)
        XCTAssertEqual(b[0].color, theme.bar)
        XCTAssertEqual(b[0].alpha, 1)
    }

    func testUnderlineIsAThinRuleAtTheLineBottom() {
        let b = boxes(.underline, active: 0)
        XCTAssertEqual(b.count, 1)
        XCTAssertEqual(b[0].kind, .underline)
        XCTAssertEqual(b[0].height, Ruler.underlineThickness)
        XCTAssertEqual(b[0].top + b[0].height, 30, accuracy: 1e-9)
        XCTAssertFalse(b[0].behindText)
        XCTAssertEqual(b[0].color, theme.text)
        XCTAssertLessThan(b[0].height, lines[0].height / 4)
        // A line shorter than the rule never makes the rule taller than the line.
        let tiny = Ruler.boxes(mode: .underline, theme: theme, lines: [LineBox(top: 10, height: 1, firstWord: 0)], active: 0, pageHeight: 50, dim: 0.3)
        XCTAssertEqual(tiny[0].height, 1)
        XCTAssertGreaterThanOrEqual(tiny[0].top, 10)
    }

    func testLightboxIsTwoDimBoxesAroundTheActiveLine() {
        for dim in [0.1, 0.3, 0.35] {
            let b = boxes(.lightbox, active: 1, dim: dim)
            XCTAssertEqual(b.count, 2)
            XCTAssertTrue(b.allSatisfy { $0.kind == .dim && $0.alpha == dim && !$0.behindText && $0.color == theme.bg })
            XCTAssertEqual(b[0].top, 0)
            XCTAssertEqual(b[0].height, 30)                    // everything above the line
            XCTAssertEqual(b[1].top, 60)
            XCTAssertEqual(b[1].height, page - 60)             // everything below the line
            // The active line itself is untouched: the boxes do not overlap it.
            XCTAssertLessThanOrEqual(b[0].top + b[0].height, lines[1].top)
            XCTAssertGreaterThanOrEqual(b[1].top, lines[1].top + lines[1].height)
        }
    }

    func testLightboxOnFirstAndLastLine() {
        let first = boxes(.lightbox, active: 0)
        XCTAssertEqual(first.count, 2)
        XCTAssertEqual(first[0].height, 0)
        XCTAssertEqual(first[1].top, 30)
        let last = boxes(.lightbox, active: 3)
        XCTAssertEqual(last[1].top, 120)
        XCTAssertEqual(last[1].height, 80)
    }

    func testShadeNeverExceedsTheSuppliedDimAndSitsBelowTheLine() {
        for dim in [0.0, 0.05, 0.1, 0.2, 0.35, 0.5, 0.9, 1.0] {
            let b = boxes(.shade, active: 1, dim: dim)
            XCTAssertEqual(b.count, 1)
            XCTAssertEqual(b[0].kind, .shade)
            XCTAssertLessThanOrEqual(b[0].alpha, dim, "dim \(dim)")
            XCTAssertLessThanOrEqual(b[0].alpha, Ruler.shadeMaxAlpha)
            XCTAssertEqual(b[0].top, 60)
            XCTAssertEqual(b[0].height, page - 60)
            XCTAssertFalse(b[0].behindText)
        }
        XCTAssertEqual(boxes(.shade, dim: 0.3)[0].alpha, 0.3, accuracy: 1e-12)
    }

    func testActiveIndexIsClamped() {
        XCTAssertEqual(boxes(.grey, active: -10), boxes(.grey, active: 0))
        XCTAssertEqual(boxes(.grey, active: 99), boxes(.grey, active: 3))
        XCTAssertEqual(Ruler.clampedActive(-1, lineCount: 4), 0)
        XCTAssertEqual(Ruler.clampedActive(2, lineCount: 4), 2)
        XCTAssertEqual(Ruler.clampedActive(4, lineCount: 4), 3)
        XCTAssertEqual(Ruler.clampedActive(7, lineCount: 0), 0)
        XCTAssertEqual(Ruler.clampedActive(7, lineCount: -3), 0)
    }

    func testGeometryNeverGoesNegative() {
        // Page shorter than the lines, and a bogus negative height.
        let odd = [LineBox(top: 10, height: -5, firstWord: 0), LineBox(top: 300, height: 30, firstWord: 3)]
        for m in RulerMode.allCases {
            for a in 0...1 {
                for b in Ruler.boxes(mode: m, theme: theme, lines: odd, active: a, pageHeight: 100, dim: 0.3) {
                    XCTAssertGreaterThanOrEqual(b.height, 0, "\(m) \(a)")
                }
            }
        }
    }

    func testBadDimValuesAreSafe() {
        XCTAssertEqual(boxes(.lightbox, dim: .nan)[0].alpha, 0)
        XCTAssertEqual(boxes(.lightbox, dim: -1)[0].alpha, 0)
        // Out-of-range values are clamped to 0...1 and then to the theme's readability cap (never 1).
        XCTAssertEqual(boxes(.lightbox, dim: 7)[0].alpha, theme.maxDimAlpha, accuracy: 1e-12)
    }

    func testSettingsDimKeepsDimmedTextReadableInEveryTheme() {
        for t in Theme.all {
            var s = ReaderSettings()
            s.themeId = t.id
            s.lightboxDim = 1.0   // user drags the slider all the way up
            s.sanitize()
            for m in [RulerMode.lightbox, .shade] {
                for box in Ruler.boxes(mode: m, theme: t, lines: lines, active: 1, pageHeight: page, dim: s.lightboxDim) {
                    let dimmed = Ruler.dimmedTextColor(theme: t, alpha: box.alpha)
                    XCTAssertGreaterThanOrEqual(Contrast.ratio(dimmed, t.bg), 4.5, "\(t.id) \(m)")
                }
            }
        }
    }

    func testLineIndexFindsTheLineHoldingAWord() {
        XCTAssertEqual(Ruler.lineIndex(containingWord: 0, lines: lines), 0)
        XCTAssertEqual(Ruler.lineIndex(containingWord: 5, lines: lines), 0)
        XCTAssertEqual(Ruler.lineIndex(containingWord: 6, lines: lines), 1)
        XCTAssertEqual(Ruler.lineIndex(containingWord: 17, lines: lines), 2)
        XCTAssertEqual(Ruler.lineIndex(containingWord: 500, lines: lines), 3)
        XCTAssertEqual(Ruler.lineIndex(containingWord: -3, lines: lines), 0)
        XCTAssertEqual(Ruler.lineIndex(containingWord: 4, lines: []), 0)
    }
}
