import XCTest
@testable import DRCore

/// The Comfort filter itself (CONTRACT-R3 section 2): tints, the saved bundle, sanitising, and `Theme.applying`.
/// The contrast grids live in `ComfortContrastTests`; the effect on stored settings lives in `ComfortSettingsTests`.
final class ComfortFilterTests: XCTestCase {
    // MARK: Tint

    func testTintColoursMatchTheContract() {
        XCTAssertEqual(ComfortTint.none.color, 0)
        XCTAssertEqual(ComfortTint.rose.color, 0xE9B8B0)
        XCTAssertEqual(ComfortTint.amber.color, 0xEFD29C)
    }

    func testTintCasesAndRawValues() {
        XCTAssertEqual(ComfortTint.allCases, [.none, .rose, .amber])
        XCTAssertEqual(ComfortTint.allCases.map(\.rawValue), ["none", "rose", "amber"])
        XCTAssertEqual(ComfortTint(rawValue: "rose"), .rose)
        XCTAssertNil(ComfortTint(rawValue: "purple"))
        XCTAssertNil(ComfortTint(rawValue: "Rose"), "raw values are exact")
    }

    func testTintsAreLightAndNeverPureWhiteOrBlack() {
        for t in [ComfortTint.rose, .amber] {
            XCTAssertNotEqual(t.color, 0xFFFFFF)
            XCTAssertNotEqual(t.color, 0x000000)
            XCTAssertLessThanOrEqual(t.color, 0xFFFFFF)
            // A pale tint, so mixing it into a cream page keeps the page light.
            XCTAssertGreaterThan(Contrast.luminance(t.color), 0.4, t.rawValue)
        }
    }

    func testTheFilterTypesAreValueTypesThatCanCrossThreads() {
        // Compile-time: ComfortTint, ComfortFilter and the settings that hold them are Sendable.
        func requireSendable<T: Sendable>(_ value: T) -> T { value }
        XCTAssertEqual(requireSendable(ComfortTint.amber), .amber)
        XCTAssertEqual(requireSendable(ComfortFilter()), ComfortFilter())
        XCTAssertEqual(requireSendable(ReaderSettings()), ReaderSettings())
        var copy = ComfortFilter()
        let original = copy
        copy.dim = 0.2
        XCTAssertNotEqual(copy, original, "a copy changes alone")
        XCTAssertEqual(original.dim, 0.06, accuracy: 1e-12)
    }

    func testTintIsEncodedAsItsName() throws {
        let data = try JSONEncoder().encode([ComfortTint.none, .rose, .amber])
        XCTAssertEqual(String(data: data, encoding: .utf8), #"["none","rose","amber"]"#)
    }

    // MARK: Defaults

    func testDefaultsMatchTheContract() {
        let f = ComfortFilter()
        XCTAssertEqual(f.tint, .rose)
        XCTAssertEqual(f.tintStrength, 0.16, accuracy: 1e-12)
        XCTAssertEqual(f.dim, 0.06, accuracy: 1e-12)
        XCTAssertTrue(f.grain)
        XCTAssertEqual(f.grainOpacity, 0.03, accuracy: 1e-12)
        XCTAssertTrue(f.gentleFocus)
        XCTAssertEqual(f.extraLineHeight, 0.05, accuracy: 1e-12)
    }

    func testRangesMatchTheContract() {
        XCTAssertEqual(ComfortFilter.tintStrengthRange, 0...0.35)
        XCTAssertEqual(ComfortFilter.dimRange, 0...0.25)
        XCTAssertEqual(ComfortFilter.grainOpacityRange, 0.02...0.05)
        XCTAssertEqual(ComfortFilter.extraLineHeightRange, 0...0.15)
        // The filter's grain strength range is the reader's own grain range.
        XCTAssertEqual(ComfortFilter.grainOpacityRange, ReaderSettings.grainOpacityRange)
        // The defaults sit inside the ranges.
        let f = ComfortFilter()
        XCTAssertTrue(ComfortFilter.tintStrengthRange.contains(f.tintStrength))
        XCTAssertTrue(ComfortFilter.dimRange.contains(f.dim))
        XCTAssertTrue(ComfortFilter.grainOpacityRange.contains(f.grainOpacity))
        XCTAssertTrue(ComfortFilter.extraLineHeightRange.contains(f.extraLineHeight))
    }

    func testTheExtraLineHeightNeverBreaksTheLineHeightRange() {
        // Even at its top, the extra fits inside what Typo.lineHeight leaves above the lowest setting.
        XCTAssertLessThanOrEqual(Typo.lineHeight.lowerBound + ComfortFilter.extraLineHeightRange.upperBound, Typo.lineHeight.upperBound)
    }

    func testTheDefaultFilterSurvivesSanitizeIntactOnEveryTheme() {
        // Turning the filter on must give the bundle the owner specified, not a silently weakened one.
        for t in Theme.all {
            var f = ComfortFilter()
            f.sanitize(for: t)
            XCTAssertEqual(f, ComfortFilter(), t.id)
        }
        for tint in ComfortTint.allCases {
            for t in Theme.all {
                var f = ComfortFilter()
                f.tint = tint
                f.sanitize(for: t)
                XCTAssertEqual(f.tintStrength, 0.16, accuracy: 1e-12, "\(t.id) \(tint)")
                XCTAssertEqual(f.dim, 0.06, accuracy: 1e-12, "\(t.id) \(tint)")
            }
        }
    }

    // MARK: Sanitize

    func testSanitizeClampsTheNumbersIntoTheirRanges() {
        // Dark page: nothing but the clamp can change the numbers, because dim is ignored there and a tint at
        // full range keeps the dark band.
        var high = ComfortFilter()
        high.tintStrength = 9; high.dim = 9; high.grainOpacity = 9; high.extraLineHeight = 9
        high.sanitize(for: .softDark)
        XCTAssertEqual(high.tintStrength, 0.35, accuracy: 1e-12)
        XCTAssertEqual(high.dim, 0.25, accuracy: 1e-12)
        XCTAssertEqual(high.grainOpacity, 0.05, accuracy: 1e-12)
        XCTAssertEqual(high.extraLineHeight, 0.15, accuracy: 1e-12)

        var low = ComfortFilter()
        low.tintStrength = -9; low.dim = -9; low.grainOpacity = -9; low.extraLineHeight = -9
        low.sanitize(for: .softDark)
        XCTAssertEqual(low.tintStrength, 0, accuracy: 1e-12)
        XCTAssertEqual(low.dim, 0, accuracy: 1e-12)
        XCTAssertEqual(low.grainOpacity, 0.02, accuracy: 1e-12)
        XCTAssertEqual(low.extraLineHeight, 0, accuracy: 1e-12)

        // Light page: the same clamp, then the contrast rule may take the dim down (see the next tests).
        var light = ComfortFilter()
        light.grainOpacity = 9; light.extraLineHeight = 9; light.dim = -4
        light.sanitize(for: .creamWhite)
        XCTAssertEqual(light.grainOpacity, 0.05, accuracy: 1e-12)
        XCTAssertEqual(light.extraLineHeight, 0.15, accuracy: 1e-12)
        XCTAssertEqual(light.dim, 0, accuracy: 1e-12)
    }

    func testSanitizeReplacesNonFiniteNumbersWithTheDefaults() {
        for theme in Theme.all {
            var f = ComfortFilter()
            f.tintStrength = .nan; f.dim = .nan; f.grainOpacity = .infinity; f.extraLineHeight = -.infinity
            f.sanitize(for: theme)
            XCTAssertEqual(f, ComfortFilter(), theme.id)
        }
    }

    func testSanitizeLeavesTheNonNumericFieldsAlone() {
        for theme in Theme.all {
            for tint in ComfortTint.allCases {
                for grain in [true, false] {
                    for focus in [true, false] {
                        var f = ComfortFilter()
                        f.tint = tint; f.grain = grain; f.gentleFocus = focus
                        f.tintStrength = 7; f.dim = 7
                        f.sanitize(for: theme)
                        XCTAssertEqual(f.tint, tint)
                        XCTAssertEqual(f.grain, grain)
                        XCTAssertEqual(f.gentleFocus, focus)
                    }
                }
            }
        }
    }

    func testSanitizeIsIdempotentAndStaysInRangeAcrossTheWholeGrid() {
        for theme in Theme.all + [.edgeLight, .edgeDark] {
            for f in ComfortGrid.everyFilter() {
                var once = f
                once.sanitize(for: theme)
                var twice = once
                twice.sanitize(for: theme)
                XCTAssertEqual(once, twice, "\(theme.id) \(f.tint) \(f.tintStrength) \(f.dim)")
                XCTAssertTrue(ComfortFilter.tintStrengthRange.contains(once.tintStrength), "\(theme.id)")
                XCTAssertTrue(ComfortFilter.dimRange.contains(once.dim), "\(theme.id)")
                XCTAssertTrue(ComfortFilter.grainOpacityRange.contains(once.grainOpacity), "\(theme.id)")
                XCTAssertTrue(ComfortFilter.extraLineHeightRange.contains(once.extraLineHeight), "\(theme.id)")
            }
        }
    }

    func testSanitizeNeverRaisesAValueAndOnlyReducesTheStrengthOnceTheDimIsGone() {
        for theme in Theme.all + [.edgeLight, .edgeDark] {
            for f in ComfortGrid.inRangeFilters() {
                var g = f
                g.sanitize(for: theme)
                XCTAssertLessThanOrEqual(g.tintStrength, f.tintStrength + 1e-12, "\(theme.id) strength")
                XCTAssertLessThanOrEqual(g.dim, f.dim + 1e-12, "\(theme.id) dim")
                if g.tintStrength < f.tintStrength - 1e-12 && !theme.dark {
                    // The dim is the first thing to give; the strength only gives when no dim is left.
                    XCTAssertEqual(g.dim, 0, accuracy: 1e-12, "\(theme.id) \(f.tint) \(f.tintStrength) \(f.dim)")
                }
                if theme.dark {
                    XCTAssertEqual(g.dim, f.dim, accuracy: 1e-12, "a dark page ignores the dim, so it is never reduced")
                }
            }
        }
    }

    func testSanitizeLeavesAnythingThatAlreadyPasses() {
        // On the shipped light pages: whenever the page worked out independently from the requested numbers passes the
        // rules, the numbers come back exactly. Whenever it fails, the dim (not the tint) gave first.
        var kept = 0, reduced = 0
        for theme in Theme.all where !theme.dark {
            for f in ComfortGrid.inRangeFilters() {
                let requested = PageRules.lightPage(theme, tint: f.tint, strength: f.tintStrength, dim: f.dim)
                let passes = PageRules.violations(requested, base: theme).isEmpty
                var g = f
                g.sanitize(for: theme)
                if passes {
                    XCTAssertEqual(g, f, "\(theme.id) \(f.tint) \(f.tintStrength) \(f.dim) passes and must be kept")
                    kept += 1
                } else {
                    XCTAssertLessThan(g.dim, f.dim, "\(theme.id) \(f.tint) \(f.tintStrength) \(f.dim) fails and must be reduced")
                    XCTAssertEqual(g.tintStrength, f.tintStrength, accuracy: 1e-12, "the dim gives before the tint does")
                    reduced += 1
                }
            }
        }
        XCTAssertGreaterThan(kept, 100)
        XCTAssertGreaterThan(reduced, 0, "the grid must reach the limit, or the test checks nothing")
    }

    func testSanitizeKeepsTheLargestDimThePageAllows() {
        // Largest, not merely safe: one more 0.01 of dim would break the page.
        for theme in Theme.all where !theme.dark {
            for tint in ComfortTint.allCases {
                var f = ComfortGrid.filter(tint, 0.35, 0.25)
                f.sanitize(for: theme)
                XCTAssertLessThan(f.dim, 0.25, "\(theme.id) \(tint): the strongest dim does not fit")
                XCTAssertGreaterThan(f.dim, 0.05, "\(theme.id) \(tint): but a useful amount of dim does")
                let ok = PageRules.lightPage(theme, tint: tint, strength: f.tintStrength, dim: f.dim)
                XCTAssertTrue(PageRules.violations(ok, base: theme).isEmpty, "\(theme.id) \(tint) at \(f.dim)")
                let over = PageRules.lightPage(theme, tint: tint, strength: f.tintStrength, dim: f.dim + 0.01)
                XCTAssertFalse(PageRules.violations(over, base: theme).isEmpty, "\(theme.id) \(tint): \(f.dim + 0.01) would break the page")
            }
        }
    }

    // MARK: Pages with no room to spare

    func testTheEdgePagesAreValidBasesAndTheFilterCannotBreakThem() {
        for base in [Theme.edgeLight, .edgeDark] {
            XCTAssertEqual(PageRules.violations(base, base: base), [], "\(base.id) is a valid plain page")
        }
        var reducedLight = 0, reducedDark = 0
        for base in [Theme.edgeLight, .edgeDark] {
            for f in ComfortGrid.everyFilter() {
                PageRules.assertFine(base.applying(f), base: base, "\(base.id) \(f.tint) \(f.tintStrength) \(f.dim)")
                var g = f
                g.sanitize(for: base)
                let clamped = min(max(f.tintStrength.isFinite ? f.tintStrength : 0.16, 0), 0.35)
                if g.tintStrength < clamped - 1e-12 { if base.dark { reducedDark += 1 } else { reducedLight += 1 } }
            }
        }
        XCTAssertGreaterThan(reducedLight, 0, "a page with no room must make the filter back its tint off")
        XCTAssertGreaterThan(reducedDark, 0, "the dark band must make the filter back its tint off")
    }

    func testEveryRuleIsEnforcedOnAPageWhereItIsTheTightestOne() {
        // On the shipped pages the muted text on the bar always runs out of contrast first, which hides the other
        // rules. These pages make each labelled pair the tight one in turn, and the filter must still keep all of them.
        func clamped(_ f: ComfortFilter) -> (strength: Double, dim: Double) {
            func c(_ v: Double, _ r: ClosedRange<Double>, _ d: Double) -> Double { v.isFinite ? min(max(v, r.lowerBound), r.upperBound) : d }
            return (c(f.tintStrength, ComfortFilter.tintStrengthRange, 0.16), c(f.dim, ComfortFilter.dimRange, 0.06))
        }
        let pages = TightPages.all()
        XCTAssertEqual(pages.map(\.pair), ["text/bg", "muted/bg", "muted/surface", "text/surface", "text/bar", "text/speak", "muted/bar", "muted/speak", "accent/bg", "accent/surface"])
        for tight in pages {
            let t = tight.theme
            XCTAssertEqual(PageRules.violations(t, base: t), [], "\(tight.pair): the plain page is valid")
            let plain = PageRules.labelledPairs(t).first { $0.name == tight.pair }!
            let plainRatio = Contrast.ratio(plain.fg, plain.bg)
            XCTAssertGreaterThanOrEqual(plainRatio, tight.minimum, tight.pair)
            XCTAssertLessThan(plainRatio, tight.minimum + 0.2, "\(tight.pair) really is the tight pair")
            var backedOff = 0
            for f in ComfortGrid.everyFilter() {
                let drawn = t.applying(f)
                let ctx = "\(tight.pair) \(f.tint) strength \(f.tintStrength) dim \(f.dim)"
                PageRules.assertFine(drawn, base: t, ctx)
                let now = PageRules.labelledPairs(drawn).first { $0.name == tight.pair }!
                XCTAssertGreaterThanOrEqual(Contrast.ratio(now.fg, now.bg), tight.minimum, ctx)
                var g = f
                g.sanitize(for: t)
                let wanted = clamped(f)
                if g.dim < wanted.dim - 1e-12 || g.tintStrength < wanted.strength - 1e-12 { backedOff += 1 }
            }
            XCTAssertGreaterThan(backedOff, 50, "\(tight.pair): the filter had to back off, so the rule was really exercised")
        }
    }

    func testAPageWithNoRoomEndsUpBarelyTintedButStillFine() {
        // edgeLight cannot take any real tint: the filter keeps what fits (a hair of rose) and nothing more.
        var f = ComfortGrid.filter(.rose, 0.35, 0.25)
        f.sanitize(for: .edgeLight)
        XCTAssertEqual(f.dim, 0, accuracy: 1e-12)
        XCTAssertLessThan(f.tintStrength, 0.1)
        let drawn = Theme.edgeLight.applying(ComfortGrid.filter(.rose, 0.35, 0.25))
        XCTAssertGreaterThanOrEqual(Contrast.ratio(drawn.muted, drawn.bg), 4.5)
        XCTAssertNotEqual(drawn.bg, Theme.edgeLight.bg, "a little tint still shows")
    }

    // MARK: maxDim

    func testMaxDimIsZeroOnDarkPages() {
        for t in Theme.all where t.dark {
            for tint in ComfortTint.allCases {
                XCTAssertEqual(ComfortGrid.filter(tint, 0.2, 0.2).maxDim(for: t), 0, t.id)
            }
        }
    }

    func testMaxDimIsTheLargestDimThePageTakes() {
        for t in Theme.all where !t.dark {
            for tint in ComfortTint.allCases {
                for strength in [0.0, 0.16, 0.35] {
                    let f = ComfortGrid.filter(tint, strength, 0.0)
                    let m = f.maxDim(for: t)
                    XCTAssertGreaterThan(m, 0.05, "\(t.id) \(tint) \(strength)")
                    XCTAssertLessThanOrEqual(m, 0.25)
                    XCTAssertEqual(m * 100, (m * 100).rounded(), accuracy: 1e-9, "whole hundredths")
                    let ok = PageRules.lightPage(t, tint: tint, strength: strength, dim: m)
                    XCTAssertTrue(PageRules.violations(ok, base: t).isEmpty, "\(t.id) \(tint) \(strength) at \(m)")
                    if m < 0.25 - 1e-9 {
                        let over = PageRules.lightPage(t, tint: tint, strength: strength, dim: m + 0.01)
                        XCTAssertFalse(PageRules.violations(over, base: t).isEmpty, "\(t.id) \(tint) \(strength): \(m + 0.01)")
                    }
                }
            }
        }
    }

    func testMaxDimDoesNotChangeTheFilter() {
        let f = ComfortGrid.filter(.amber, 0.3, 0.2)
        let copy = f
        _ = f.maxDim(for: .oat)
        XCTAssertEqual(f, copy)
    }

    // MARK: applying

    func testApplyingNoTintAndNoDimReturnsTheSameColours() {
        for t in Theme.all + [.edgeLight, .edgeDark] {
            var f = ComfortFilter()
            f.tint = .none
            f.dim = 0
            XCTAssertEqual(t.applying(f), t, "\(t.id): tint none, dim 0")
            f.tintStrength = 0.35
            XCTAssertEqual(t.applying(f), t, "\(t.id): strength does nothing without a tint")
            // A tint at strength 0 and no dim is the plain page as well.
            for tint in ComfortTint.allCases {
                var g = ComfortFilter()
                g.tint = tint; g.tintStrength = 0; g.dim = 0
                XCTAssertEqual(t.applying(g), t, "\(t.id): \(tint) at strength 0, dim 0")
            }
        }
    }

    func testApplyingTheDefaultFilterChangesThePageColours() {
        for t in Theme.all {
            let drawn = t.applying(ComfortFilter())
            XCTAssertNotEqual(drawn.bg, t.bg, t.id)
            XCTAssertNotEqual(drawn.surface, t.surface, t.id)
            XCTAssertNotEqual(drawn.bar, t.bar, t.id)
            XCTAssertNotEqual(drawn.speak, t.speak, t.id)
        }
    }

    func testApplyingNeverTouchesTheInkTheAccentOrTheIdentity() {
        for t in Theme.all {
            for f in ComfortGrid.everyFilter() {
                let drawn = t.applying(f)
                XCTAssertEqual(PageRules.unchangedParts(drawn, base: t), [], "\(t.id) \(f.tint) \(f.tintStrength) \(f.dim)")
            }
        }
    }

    func testApplyingMixesTowardTheTintThenDims() {
        // The default filter is accepted in full on the shipped light pages, so the result is exactly the contract's
        // recipe: each page colour moves toward the tint by the strength, then toward black by the dim.
        for t in Theme.all where !t.dark {
            let drawn = t.applying(ComfortFilter())
            let tinted = Contrast.mix(ComfortTint.rose.color, t.bg, alpha: 0.16)
            XCTAssertEqual(drawn.bg, Contrast.mix(0x000000, tinted, alpha: 0.06), t.id)
            XCTAssertEqual(drawn.surface, Contrast.mix(0x000000, Contrast.mix(ComfortTint.rose.color, t.surface, alpha: 0.16), alpha: 0.06), t.id)
            XCTAssertEqual(drawn.bar, Contrast.mix(0x000000, Contrast.mix(ComfortTint.rose.color, t.bar, alpha: 0.16), alpha: 0.06), t.id)
            XCTAssertEqual(drawn.speak, Contrast.mix(0x000000, Contrast.mix(ComfortTint.rose.color, t.speak, alpha: 0.16), alpha: 0.06), t.id)
        }
    }

    func testTheTintPullsThePageTowardItsColour() {
        for t in Theme.all where !t.dark {
            for tint in [ComfortTint.rose, .amber] {
                let base = Contrast.rgb(t.bg), target = Contrast.rgb(tint.color)
                let drawn = Contrast.rgb(t.applying(ComfortGrid.filter(tint, 0.2, 0)).bg)
                // Every channel moves toward the tint colour (never past it, never away from it).
                for (b, d, g) in [(base.r, drawn.r, target.r), (base.g, drawn.g, target.g), (base.b, drawn.b, target.b)] {
                    XCTAssertLessThanOrEqual(abs(d - g), abs(b - g), "\(t.id) \(tint)")
                }
            }
        }
        // Rose is red-leaning, amber yellow-leaning: the blue channel falls furthest on amber.
        let rose = Contrast.rgb(Theme.creamWhite.applying(ComfortGrid.filter(.rose, 0.3, 0)).bg)
        let amber = Contrast.rgb(Theme.creamWhite.applying(ComfortGrid.filter(.amber, 0.3, 0)).bg)
        XCTAssertGreaterThan(rose.b, amber.b)
        XCTAssertLessThan(rose.g, amber.g)
    }

    func testTheShiftGrowsWithTheStrength() {
        func distance(_ a: UInt32, _ b: UInt32) -> Int {
            let x = Contrast.rgb(a), y = Contrast.rgb(b)
            return abs(x.r - y.r) + abs(x.g - y.g) + abs(x.b - y.b)
        }
        for t in Theme.all {
            for tint in [ComfortTint.rose, .amber] {
                var last = -1
                for s in ComfortGrid.strengths {
                    let drawn = t.applying(ComfortGrid.filter(tint, s, 0))
                    let d = distance(drawn.bg, t.bg)
                    XCTAssertGreaterThanOrEqual(d, last, "\(t.id) \(tint) strength \(s)")
                    last = d
                }
                XCTAssertGreaterThan(last, 0, "\(t.id) \(tint): the strongest tint shows")
            }
        }
    }

    func testDarkPagesTakeATintAtTheSameLightness() {
        // A dark page can only change hue, not get lighter, or its contrast band (9...12:1) would go.
        for t in Theme.all where t.dark {
            for tint in [ComfortTint.rose, .amber] {
                let drawn = t.applying(ComfortGrid.filter(tint, 0.35, 0.25))
                let base = Contrast.rgb(t.bg), shifted = Contrast.rgb(drawn.bg)
                XCTAssertGreaterThan(shifted.r, shifted.b, "\(t.id) \(tint) leans warm")
                XCTAssertGreaterThan(abs(shifted.r - base.r) + abs(shifted.g - base.g) + abs(shifted.b - base.b), 2, "\(t.id) \(tint) shows")
                XCTAssertEqual(Contrast.luminance(drawn.bg), Contrast.luminance(t.bg), accuracy: 0.01, "\(t.id) \(tint) keeps its lightness")
            }
        }
    }

    func testDarkPagesIgnoreTheDim() {
        for t in Theme.all where t.dark {
            for tint in ComfortTint.allCases {
                let a = t.applying(ComfortGrid.filter(tint, 0.16, 0))
                let b = t.applying(ComfortGrid.filter(tint, 0.16, 0.25))
                XCTAssertEqual(a, b, "\(t.id) \(tint)")
            }
        }
    }

    func testLightPagesGetDarkerWithTheDim() {
        for t in Theme.all where !t.dark {
            var last = Contrast.luminance(t.bg) + 1
            for d in [0.0, 0.03, 0.06, 0.1, 0.12] {
                let l = Contrast.luminance(t.applying(ComfortGrid.filter(.none, 0, d)).bg)
                XCTAssertLessThan(l, last, "\(t.id) dim \(d)")
                last = l
            }
        }
    }

    func testApplyingDoesNotMutateTheFilter() {
        let f = ComfortGrid.filter(.rose, 0.35, 0.25)   // too strong for a light page: it would be reduced
        let copy = f
        _ = Theme.oat.applying(f)
        XCTAssertEqual(f, copy)
    }

    // MARK: Codable

    func testRoundTrip() throws {
        var f = ComfortFilter()
        f.tint = .amber; f.tintStrength = 0.21; f.dim = 0.11; f.grain = false; f.grainOpacity = 0.045
        f.gentleFocus = false; f.extraLineHeight = 0.12
        let back = try JSONDecoder().decode(ComfortFilter.self, from: JSONEncoder().encode(f))
        XCTAssertEqual(back, f)
    }

    func testDefaultsRoundTrip() throws {
        let back = try JSONDecoder().decode(ComfortFilter.self, from: JSONEncoder().encode(ComfortFilter()))
        XCTAssertEqual(back, ComfortFilter())
    }

    func testEncodedKeys() throws {
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(ComfortFilter())) as? [String: Any]
        XCTAssertEqual(Set(object?.keys.map { $0 } ?? []),
                       ["tint", "tintStrength", "dim", "grain", "grainOpacity", "gentleFocus", "extraLineHeight"])
        XCTAssertEqual(object?["tint"] as? String, "rose")
        XCTAssertEqual(object?["grain"] as? Bool, true)
    }

    func testDecodingEmptyObjectGivesDefaults() throws {
        XCTAssertEqual(try JSONDecoder().decode(ComfortFilter.self, from: Data("{}".utf8)), ComfortFilter())
    }

    func testDecodingANonObjectGivesDefaults() throws {
        for json in ["[1,2,3]", "7", #""rose""#, "true", "null"] {
            XCTAssertEqual(try JSONDecoder().decode(ComfortFilter.self, from: Data(json.utf8)), ComfortFilter(), json)
        }
    }

    func testDecodingKeepsKnownKeysAndIgnoresUnknownOnes() throws {
        let json = #"{"tint":"amber","dim":0.2,"hologram":{"a":[1,2]},"gentleFocus":false}"#
        let f = try JSONDecoder().decode(ComfortFilter.self, from: Data(json.utf8))
        XCTAssertEqual(f.tint, .amber)
        XCTAssertEqual(f.dim, 0.2, accuracy: 1e-12)
        XCTAssertFalse(f.gentleFocus)
        XCTAssertEqual(f.tintStrength, 0.16, accuracy: 1e-12, "missing -> default")
        XCTAssertTrue(f.grain)
        XCTAssertEqual(f.grainOpacity, 0.03, accuracy: 1e-12)
        XCTAssertEqual(f.extraLineHeight, 0.05, accuracy: 1e-12)
    }

    func testDecodingDamagedValuesFallsBackKeyByKey() throws {
        let json = #"{"tint":"purple","tintStrength":"lots","dim":0.1,"grain":"yes","grainOpacity":null,"gentleFocus":false,"extraLineHeight":[1]}"#
        let f = try JSONDecoder().decode(ComfortFilter.self, from: Data(json.utf8))
        XCTAssertEqual(f.tint, .rose, "unknown tint -> default")
        XCTAssertEqual(f.tintStrength, 0.16, accuracy: 1e-12, "wrong type -> default")
        XCTAssertEqual(f.dim, 0.1, accuracy: 1e-12, "the good key survives")
        XCTAssertTrue(f.grain, "wrong type -> default")
        XCTAssertEqual(f.grainOpacity, 0.03, accuracy: 1e-12, "null -> default")
        XCTAssertFalse(f.gentleFocus, "the good key survives")
        XCTAssertEqual(f.extraLineHeight, 0.05, accuracy: 1e-12, "wrong type -> default")
    }

    func testEveryTintSurvivesTheRoundTrip() throws {
        for tint in ComfortTint.allCases {
            var f = ComfortFilter()
            f.tint = tint
            let back = try JSONDecoder().decode(ComfortFilter.self, from: JSONEncoder().encode(f))
            XCTAssertEqual(back.tint, tint)
        }
    }

    func testIntegerJSONNumbersDecodeAsDoubles() throws {
        let f = try JSONDecoder().decode(ComfortFilter.self, from: Data(#"{"tintStrength":0,"dim":0,"extraLineHeight":0}"#.utf8))
        XCTAssertEqual(f.tintStrength, 0)
        XCTAssertEqual(f.dim, 0)
        XCTAssertEqual(f.extraLineHeight, 0)
    }
}
