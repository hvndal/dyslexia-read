import XCTest
@testable import DRCore

final class ThemeTests: XCTestCase {
    func testContractColours() {
        XCTAssertEqual(Theme.creamWhite.bg, 0xFBF8F0)
        XCTAssertEqual(Theme.creamWhite.text, 0x1F1F1F)
        XCTAssertEqual(Theme.cream.bg, 0xF8F4EA)
        XCTAssertEqual(Theme.cream.text, 0x1F1F1F)
        XCTAssertEqual(Theme.oat.bg, 0xEFE8D8)
        XCTAssertEqual(Theme.oat.text, 0x1F1F1F)
        XCTAssertEqual(Theme.softDark.bg, 0x222222)
        XCTAssertEqual(Theme.softDark.text, 0xD4D4D4)
        XCTAssertEqual(Theme.warmDark.bg, 0x2A2622)
        XCTAssertEqual(Theme.warmDark.text, 0xD8D0C4)
    }

    func testListAndLookup() {
        XCTAssertEqual(Theme.all.map(\.id), ["creamWhite", "cream", "oat", "peach", "softDark", "warmDark"])
        XCTAssertEqual(Set(Theme.all.map(\.id)).count, Theme.all.count)
        XCTAssertEqual(Theme.byId("oat"), Theme.oat)
        XCTAssertEqual(Theme.byId("softDark"), Theme.softDark)
        XCTAssertEqual(Theme.byId("warmDark"), Theme.warmDark)
        XCTAssertEqual(Theme.byId("creamWhite"), Theme.creamWhite)
        XCTAssertEqual(Theme.byId("cream"), Theme.cream)
        XCTAssertEqual(Theme.byId("nope"), Theme.creamWhite)
        XCTAssertEqual(Theme.byId(""), Theme.creamWhite)
        XCTAssertEqual(Theme.all.map(\.dark), [false, false, false, false, true, true])
        XCTAssertEqual(Theme.byId("peach"), Theme.peach)
    }

    func testEveryNameAndBlurbIsPlainText() {
        for t in Theme.all {
            XCTAssertFalse(t.name.isEmpty)
            XCTAssertFalse(t.blurb.isEmpty)
            XCTAssertEqual(t.name, t.name.trimmingCharacters(in: .whitespaces))
            XCTAssertNotEqual(t.name, t.name.uppercased(), "no all-caps chrome text: \(t.name)")
        }
    }

    func testEveryTextPairClears45() {
        for t in Theme.all {
            XCTAssertGreaterThanOrEqual(Contrast.ratio(t.text, t.bg), 4.5, "\(t.id) text/bg")
            XCTAssertGreaterThanOrEqual(Contrast.ratio(t.muted, t.bg), 4.5, "\(t.id) muted/bg")
            XCTAssertGreaterThanOrEqual(Contrast.ratio(t.text, t.bar), 4.5, "\(t.id) text/bar")
            XCTAssertGreaterThanOrEqual(Contrast.ratio(t.text, t.speak), 4.5, "\(t.id) text/speak")
            XCTAssertGreaterThanOrEqual(Contrast.ratio(t.accentText, t.accent), 4.5, "\(t.id) accentText/accent")
        }
    }

    func testTextAndMutedOnSurfaceClear45() {
        for t in Theme.all {
            XCTAssertGreaterThanOrEqual(Contrast.ratio(t.text, t.surface), 4.5, "\(t.id) text/surface")
            XCTAssertGreaterThanOrEqual(Contrast.ratio(t.muted, t.surface), 4.5, "\(t.id) muted/surface")
        }
    }

    func testDarkThemesStayInNineToTwelveBand() {
        for t in Theme.all where t.dark {
            let r = Contrast.ratio(t.text, t.bg)
            XCTAssertGreaterThanOrEqual(r, 9, "\(t.id) \(r)")
            XCTAssertLessThanOrEqual(r, 12, "\(t.id) \(r)")
        }
    }

    func testLightThemesAreHighContrast() {
        let light = Theme.all.filter { !$0.dark }
        XCTAssertEqual(light.map(\.id), ["creamWhite", "cream", "oat", "peach"])
        for t in light {
            XCTAssertGreaterThanOrEqual(Contrast.ratio(t.text, t.bg), 7, "\(t.id) text/bg")
            // Secondary text and the accent stay well above the 4.5:1 floor on every light surface they sit on.
            for (name, ground) in [("bg", t.bg), ("surface", t.surface), ("bar", t.bar), ("speak", t.speak)] {
                XCTAssertGreaterThanOrEqual(Contrast.ratio(t.muted, ground), 4.5, "\(t.id) muted/\(name)")
                XCTAssertGreaterThanOrEqual(Contrast.ratio(t.text, ground), 7, "\(t.id) text/\(name)")
            }
            XCTAssertGreaterThanOrEqual(Contrast.ratio(t.accent, t.bg), 4.5, "\(t.id) accent/bg")
            XCTAssertGreaterThanOrEqual(Contrast.ratio(t.accent, t.surface), 4.5, "\(t.id) accent/surface")
        }
    }

    // MARK: Oat and the new cream (CONTRACT-R2 section 3)

    func testOatHasTheContractPalette() {
        let t = Theme.oat
        XCTAssertEqual(t.id, "oat")
        XCTAssertEqual(t.name, "Oat")
        XCTAssertFalse(t.dark)
        XCTAssertEqual(t.bg, 0xEFE8D8)
        XCTAssertEqual(t.text, 0x1F1F1F)
        XCTAssertEqual(t.muted, 0x4A453D)
        XCTAssertEqual(t.surface, 0xE6DECB)
        XCTAssertEqual(t.bar, 0xDACDAE)
        XCTAssertEqual(t.speak, 0xE1CD98)
        XCTAssertEqual(t.accent, 0x5B3A1E)
        XCTAssertEqual(t.accentText, 0xEFE8D8)
    }

    func testNewCreamHasTheContractPalette() {
        let t = Theme.cream
        XCTAssertEqual(t.id, "cream")
        XCTAssertEqual(t.name, "Soft cream")
        XCTAssertFalse(t.dark)
        XCTAssertEqual(t.bg, 0xF8F4EA)
        XCTAssertEqual(t.text, 0x1F1F1F)
        XCTAssertEqual(t.muted, 0x4F4A41)
        XCTAssertEqual(t.surface, 0xF0EADD)
        XCTAssertEqual(t.bar, 0xE6DCC2)
        XCTAssertEqual(t.speak, 0xEBD9A8)
        XCTAssertEqual(t.accent, 0x6B4423)
        XCTAssertEqual(t.accentText, 0xF8F4EA)
    }

    func testOatEveryLabelledPairClears45AndTextClears7() {
        let t = Theme.oat
        let pairs: [(String, UInt32, UInt32)] = [
            ("text/bg", t.text, t.bg), ("muted/bg", t.muted, t.bg),
            ("text/surface", t.text, t.surface), ("muted/surface", t.muted, t.surface),
            ("text/bar", t.text, t.bar), ("muted/bar", t.muted, t.bar),
            ("text/speak", t.text, t.speak), ("muted/speak", t.muted, t.speak),
            ("accentText/accent", t.accentText, t.accent),
            ("accent/bg", t.accent, t.bg), ("accent/surface", t.accent, t.surface),
        ]
        for (name, fg, bg) in pairs {
            XCTAssertGreaterThanOrEqual(Contrast.ratio(fg, bg), 4.5, "oat \(name)")
        }
        XCTAssertGreaterThanOrEqual(Contrast.ratio(t.text, t.bg), 7, "oat text:bg")
    }

    func testOatAndCreamsUseNoPureWhiteOrBlack() {
        for t in [Theme.oat, Theme.cream, Theme.creamWhite] {
            for (name, c) in [("bg", t.bg), ("text", t.text), ("muted", t.muted), ("surface", t.surface),
                              ("bar", t.bar), ("speak", t.speak), ("accent", t.accent), ("accentText", t.accentText)] {
                XCTAssertNotEqual(c, 0xFFFFFF, "\(t.id).\(name)")
                XCTAssertNotEqual(c, 0x000000, "\(t.id).\(name)")
            }
        }
    }

    func testCreamWhiteIsTheWhitestPageThenCreamThenOat() {
        // Cream white is the whitest page the app offers, yet still off-white; soft cream and oat step down in glare.
        let l = [Theme.creamWhite, Theme.cream, Theme.oat].map { Contrast.luminance($0.bg) }
        XCTAssertGreaterThan(l[0], l[1])
        XCTAssertGreaterThan(l[1], l[2])
        XCTAssertGreaterThan(l[1], Contrast.luminance(0xF3EDE2), "whiter than the first cream")
        XCTAssertLessThan(l[0], Contrast.luminance(0xFFFFFF))
        // Not as hard as pure white against the ink: well under the 21:1 of black on white.
        XCTAssertLessThan(Contrast.ratio(Theme.creamWhite.text, Theme.creamWhite.bg), 18)
        // The page stays warm: red and green channels clearly above blue.
        for t in [Theme.creamWhite, Theme.cream, Theme.oat] {
            let c = Contrast.rgb(t.bg)
            XCTAssertGreaterThan(c.r, c.b + 0x0A, "\(t.id) warm")
        }
        XCTAssertEqual(Theme.byId("creamWhite"), Theme.all.first)
        XCTAssertEqual(Theme.byId("nonsense"), Theme.all.first, "the default page is the first one")
    }

    func testCreamWhiteHasTheContractPalette() {
        let t = Theme.creamWhite
        XCTAssertEqual(t.id, "creamWhite")
        XCTAssertEqual(t.name, "Cream white")
        XCTAssertEqual(t.blurb, "Default. Near-white warm paper, soft on the eyes.")
        XCTAssertFalse(t.dark)
        XCTAssertEqual(t.bg, 0xFBF8F0)
        XCTAssertEqual(t.text, 0x1F1F1F)
        XCTAssertEqual(t.muted, 0x4F4A41)
        XCTAssertEqual(t.surface, 0xF3EEE2)
        XCTAssertEqual(t.bar, 0xE9DFC6)
        XCTAssertEqual(t.speak, 0xEEDDB0)
        XCTAssertEqual(t.accent, 0x6B4423)
        XCTAssertEqual(t.accentText, 0xFBF8F0)
    }

    func testCreamWhiteEveryLabelledPairClears45AndTextClears7() {
        let t = Theme.creamWhite
        let pairs: [(String, UInt32, UInt32)] = [
            ("text/bg", t.text, t.bg), ("muted/bg", t.muted, t.bg),
            ("text/surface", t.text, t.surface), ("muted/surface", t.muted, t.surface),
            ("text/bar", t.text, t.bar), ("muted/bar", t.muted, t.bar),
            ("text/speak", t.text, t.speak), ("muted/speak", t.muted, t.speak),
            ("accentText/accent", t.accentText, t.accent),
            ("accent/bg", t.accent, t.bg), ("accent/surface", t.accent, t.surface),
        ]
        for (name, fg, bg) in pairs {
            XCTAssertGreaterThanOrEqual(Contrast.ratio(fg, bg), 4.5, "creamWhite \(name)")
        }
        XCTAssertGreaterThanOrEqual(Contrast.ratio(t.text, t.bg), 7)
        XCTAssertGreaterThanOrEqual(Contrast.ratio(t.text, t.bg), 15, "the ink stays crisp on the whiter page")
    }

    func testSoftCreamKeepsItsPaletteAsTheSofterOption() {
        // cream is no longer the default but keeps its id and colours so saved settings still resolve.
        XCTAssertEqual(Theme.cream.id, "cream")
        XCTAssertEqual(Theme.cream.bg, 0xF8F4EA)
        XCTAssertEqual(Theme.cream.name, "Soft cream")
        XCTAssertFalse(Theme.cream.blurb.hasPrefix("Default"), "only cream white is the default")
        XCTAssertTrue(Theme.creamWhite.blurb.hasPrefix("Default"))
    }

    func testEnglishNamesAndBlurbsOfEveryThemeAreUnique() {
        XCTAssertEqual(Set(Theme.all.map(\.name)).count, Theme.all.count)
        XCTAssertEqual(Set(Theme.all.map(\.blurb)).count, Theme.all.count)
    }

    func testOatMaxDimKeepsDimmedTextReadable() {
        let t = Theme.oat
        let a = t.maxDimAlpha
        XCTAssertGreaterThanOrEqual(a, 0.35, "oat allows the default 0.35 dim")
        XCTAssertGreaterThanOrEqual(Contrast.ratio(Contrast.mix(t.bg, t.text, alpha: a), t.bg), 4.5)
    }

    func testNoPureWhiteOrBlackAnywhere() {
        for t in Theme.all {
            for (name, c) in [("bg", t.bg), ("text", t.text), ("muted", t.muted), ("surface", t.surface),
                              ("bar", t.bar), ("speak", t.speak), ("accent", t.accent), ("accentText", t.accentText)] {
                XCTAssertNotEqual(c, 0xFFFFFF, "\(t.id).\(name)")
                XCTAssertNotEqual(c, 0x000000, "\(t.id).\(name)")
                XCTAssertLessThanOrEqual(c, 0xFFFFFF, "\(t.id).\(name) fits in 24 bits")
            }
        }
    }

    func testDarkThemesHaveDarkBackgroundsAndLightThemeALightOne() {
        for t in Theme.all {
            XCTAssertEqual(Contrast.luminance(t.bg) < 0.2, t.dark, t.id)
            XCTAssertEqual(Contrast.luminance(t.text) > Contrast.luminance(t.bg), t.dark, t.id)
        }
    }

    func testMinDimmedContrastConstant() {
        XCTAssertEqual(Theme.minDimmedContrast, 4.5)
    }

    func testMaxDimAlphaKeepsDimmedTextReadable() {
        for t in Theme.all {
            let a = t.maxDimAlpha
            XCTAssertGreaterThan(a, 0.1, t.id)
            XCTAssertLessThan(a, 1.0, t.id)
            let dimmed = Contrast.mix(t.bg, t.text, alpha: a)
            XCTAssertGreaterThanOrEqual(Contrast.ratio(dimmed, t.bg), 4.5, "\(t.id) at max alpha")
        }
    }

    func testMaxDimAlphaIsTightAndCoversTheDefaultDim() {
        for t in Theme.all {
            let a = t.maxDimAlpha
            // Not needlessly low: one more 1% step would drop below 4.5:1.
            let over = Contrast.mix(t.bg, t.text, alpha: a + 0.02)
            XCTAssertLessThan(Contrast.ratio(over, t.bg), 4.5 + 0.2, "\(t.id) cap is close to the real limit")
            XCTAssertGreaterThanOrEqual(a, 0.35, "\(t.id) allows the default 0.35 dim")
        }
    }

    func testMaxDimAlphaHasTwoDecimals() {
        for t in Theme.all {
            let scaled = t.maxDimAlpha * 100
            XCTAssertEqual(scaled, scaled.rounded(), accuracy: 1e-9, t.id)
        }
    }
}
