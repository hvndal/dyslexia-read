import XCTest
@testable import DRCore

/// Contrast of every labelled pair, for every theme as shipped and for every theme under a grid of comfort filters
/// (tint x strength x dim, in range and out of range). The rules are re-derived in `PageRules`, not read back from the
/// production code.
final class ComfortContrastTests: XCTestCase {
    // MARK: The plain themes

    func testEveryPlainThemeIsAValidPage() {
        for t in Theme.all {
            XCTAssertEqual(PageRules.violations(t, base: t), [], t.id)
        }
    }

    func testLightThemesKeepTextAtSevenAndEveryLabelledPairAtFourPointFive() {
        let light = Theme.all.filter { !$0.dark }
        XCTAssertEqual(light.map(\.id), ["creamWhite", "cream", "oat", "peach"])
        for t in light {
            XCTAssertGreaterThanOrEqual(Contrast.ratio(t.text, t.bg), 7, "\(t.id) text:bg")
            for p in PageRules.labelledPairs(t) {
                XCTAssertGreaterThanOrEqual(Contrast.ratio(p.fg, p.bg), 4.5, "\(t.id) \(p.name)")
            }
        }
    }

    func testDarkThemesStayInTheBandAndClearEveryPairThatIsDrawn() {
        for t in Theme.all where t.dark {
            let main = Contrast.ratio(t.text, t.bg)
            XCTAssertGreaterThanOrEqual(main, 9, t.id)
            XCTAssertLessThanOrEqual(main, 12, t.id)
            for p in PageRules.labelledPairs(t) where p.name != "muted/speak" {
                XCTAssertGreaterThanOrEqual(Contrast.ratio(p.fg, p.bg), 4.5, "\(t.id) \(p.name)")
            }
            // Muted text is never drawn on the spoken-word tint (the reader paints body text there), and on the two
            // shipped dark pages that pair has always been below 4.5:1. Pin it so the filter can never make it worse.
            let plain = Contrast.ratio(t.muted, t.speak)
            XCTAssertLessThan(plain, 4.5, "\(t.id) muted/speak: if this now clears 4.5, add it to the required pairs")
            XCTAssertGreaterThan(plain, 3.5, "\(t.id) muted/speak")
        }
    }

    // MARK: Every theme under every filter

    func testEveryThemeUnderEveryFilterKeepsItsContrastRules() {
        var pages = 0
        for t in Theme.all {
            for f in ComfortGrid.everyFilter() {
                let drawn = t.applying(f)
                PageRules.assertFine(drawn, base: t, "\(t.id) \(f.tint) strength \(f.tintStrength) dim \(f.dim)")
                pages += 1
            }
        }
        XCTAssertEqual(pages, 6 * 3 * 15 * 14, "6 themes x 3 tints x 15 strengths x 14 dims")
    }

    func testLightThemesUnderEveryFilterClearSevenOnTextAndFourPointFiveOnEveryPair() {
        for t in Theme.all where !t.dark {
            for f in ComfortGrid.everyFilter() {
                let drawn = t.applying(f)
                let ctx = "\(t.id) \(f.tint) strength \(f.tintStrength) dim \(f.dim)"
                XCTAssertGreaterThanOrEqual(Contrast.ratio(drawn.text, drawn.bg), 7, "\(ctx) text:bg")
                for p in PageRules.labelledPairs(drawn) {
                    XCTAssertGreaterThanOrEqual(Contrast.ratio(p.fg, p.bg), 4.5, "\(ctx) \(p.name)")
                }
            }
        }
    }

    func testDarkThemesUnderEveryFilterStayInTheNineToTwelveBand() {
        for t in Theme.all where t.dark {
            for f in ComfortGrid.everyFilter() {
                let drawn = t.applying(f)
                let r = Contrast.ratio(drawn.text, drawn.bg)
                let ctx = "\(t.id) \(f.tint) strength \(f.tintStrength) dim \(f.dim)"
                XCTAssertGreaterThanOrEqual(r, 9, ctx)
                XCTAssertLessThanOrEqual(r, 12, ctx)
                // The other pairs that clear 4.5:1 on the plain page still do.
                for p in PageRules.labelledPairs(drawn) where p.name != "text/bg" {
                    let before = PageRules.labelledPairs(t).first { $0.name == p.name }!
                    if Contrast.ratio(before.fg, before.bg) >= 4.5 {
                        XCTAssertGreaterThanOrEqual(Contrast.ratio(p.fg, p.bg), 4.5, "\(ctx) \(p.name)")
                    }
                }
            }
        }
    }

    func testNoFilterEverProducesPureWhiteOrPureBlack() {
        for t in Theme.all {
            for f in ComfortGrid.everyFilter() {
                let drawn = t.applying(f)
                for c in PageRules.colours(drawn) {
                    XCTAssertNotEqual(c.value, 0xFFFFFF, "\(t.id) \(f.tint) \(f.tintStrength) \(f.dim) \(c.name)")
                    XCTAssertNotEqual(c.value, 0x000000, "\(t.id) \(f.tint) \(f.tintStrength) \(f.dim) \(c.name)")
                    XCTAssertLessThanOrEqual(c.value, 0xFFFFFF)
                }
            }
        }
    }

    func testTheDefaultFilterOnEveryThemeIsComfortablyInsideTheRules() {
        // Not just passing: the default bundle leaves real headroom, so a slightly stronger setting is possible too.
        for t in Theme.all {
            let drawn = t.applying(ComfortFilter())
            PageRules.assertFine(drawn, base: t, "\(t.id) default filter")
            if t.dark {
                XCTAssertGreaterThan(Contrast.ratio(drawn.text, drawn.bg), 9.5, t.id)
                XCTAssertLessThan(Contrast.ratio(drawn.text, drawn.bg), 11.5, t.id)
            } else {
                XCTAssertGreaterThan(Contrast.ratio(drawn.text, drawn.bg), 10, "\(t.id) still crisp")
                XCTAssertGreaterThan(Contrast.ratio(drawn.muted, drawn.bg), 5.5, "\(t.id) muted")
            }
        }
    }

    func testTheStrongestSettingsPageStillClearsTheRulesOnEveryTheme() {
        // What the settings screen offers at the very top of every slider.
        for t in Theme.all {
            for tint in ComfortTint.allCases {
                let drawn = t.applying(ComfortGrid.filter(tint, 0.35, 0.25))
                PageRules.assertFine(drawn, base: t, "\(t.id) \(tint) at the top of every slider")
            }
        }
    }

    // MARK: Dimmed text on the tinted page (the gentle focus band)

    func testTheFocusBandCapStaysUsefulOnEveryTintedPage() {
        // `maxDimAlpha` of the page as drawn: dimmed text there must keep 4.5:1, and the cap must stay high enough for
        // a real focus band. (The lightbox dim never goes below 0.10, and its default is 0.35.)
        var lowest = 1.0
        for t in Theme.all {
            for f in ComfortGrid.everyFilter() {
                let drawn = t.applying(f)
                let cap = drawn.maxDimAlpha
                lowest = min(lowest, cap)
                let dimmed = Contrast.mix(drawn.bg, drawn.text, alpha: cap)
                XCTAssertGreaterThanOrEqual(Contrast.ratio(dimmed, drawn.bg), 4.5, "\(t.id) \(f.tint) \(f.tintStrength) \(f.dim)")
                XCTAssertGreaterThanOrEqual(cap, ReaderSettings.lightboxDimMin, "\(t.id) \(f.tint) \(f.tintStrength) \(f.dim)")
            }
        }
        XCTAssertGreaterThanOrEqual(lowest, 0.25, "the focus band can still dim well on the tinted pages")
    }

    // MARK: The accent buttons stay readable

    func testAccentButtonsAndLinksStayReadableOnTheTintedPage() {
        for t in Theme.all {
            for f in ComfortGrid.inRangeFilters() {
                let d = t.applying(f)
                XCTAssertGreaterThanOrEqual(Contrast.ratio(d.accentText, d.accent), 4.5, "\(t.id) accentText on accent")
                XCTAssertGreaterThanOrEqual(Contrast.ratio(d.accent, d.bg), 4.5, "\(t.id) accent on page")
                XCTAssertGreaterThanOrEqual(Contrast.ratio(d.accent, d.surface), 4.5, "\(t.id) accent on panel")
            }
        }
    }

    // MARK: Dimmed light pages stay light pages

    func testALightPageStaysALightPageWhateverTheFilter() {
        for t in Theme.all where !t.dark {
            for f in ComfortGrid.everyFilter() {
                let drawn = t.applying(f)
                XCTAssertGreaterThan(Contrast.luminance(drawn.bg), 0.4, "\(t.id) \(f.tint) \(f.tintStrength) \(f.dim)")
                XCTAssertGreaterThan(Contrast.luminance(drawn.bg), Contrast.luminance(drawn.text) * 10)
            }
        }
        for t in Theme.all where t.dark {
            for f in ComfortGrid.everyFilter() {
                XCTAssertLessThan(Contrast.luminance(t.applying(f).bg), 0.05, "\(t.id) stays dark")
            }
        }
    }
}
