import XCTest
@testable import DRCore

/// `AccentSupport` (CONTRACT-R3 section 3): the line-height floor that keeps stacked accents off the line above.
final class AccentSupportTests: XCTestCase {
    /// The 27 UI locales of CONTRACT-R2 section 5, with the floor each one needs.
    private let table: [(code: String, floor: Double)] = [
        ("en", 1.5), ("es", 1.55), ("fr", 1.55), ("fr-CA", 1.55), ("de", 1.5), ("it", 1.55), ("pt-BR", 1.55), ("pt-PT", 1.55),
        ("nl", 1.5), ("sv", 1.5), ("da", 1.5), ("nb", 1.5), ("fi", 1.5), ("pl", 1.6), ("cs", 1.6), ("sk", 1.6), ("hu", 1.6),
        ("ro", 1.55), ("hr", 1.6), ("ca", 1.55), ("tr", 1.6), ("id", 1.5), ("ms", 1.5), ("vi", 1.65), ("et", 1.6), ("lv", 1.6), ("lt", 1.6),
    ]

    func testTheTableCoversAllTwentySevenUILocales() {
        XCTAssertEqual(table.count, 27)
        XCTAssertEqual(Set(table.map(\.code)).count, 27)
    }

    func testEveryUILocaleGetsItsFloor() {
        for (code, floor) in table {
            XCTAssertEqual(AccentSupport.minLineHeight(forLanguage: code), floor, accuracy: 1e-12, code)
        }
    }

    func testTheContractGroups() {
        for code in ["fr", "es", "pt", "it", "ca", "ro"] {
            XCTAssertEqual(AccentSupport.minLineHeight(forLanguage: code), 1.55, accuracy: 1e-12, code)
        }
        for code in ["pl", "cs", "sk", "hu", "hr", "tr", "lv", "lt", "et"] {
            XCTAssertEqual(AccentSupport.minLineHeight(forLanguage: code), 1.6, accuracy: 1e-12, code)
        }
        XCTAssertEqual(AccentSupport.minLineHeight(forLanguage: "vi"), 1.65, accuracy: 1e-12)
        for code in ["en", "de", "nl", "sv", "da", "nb", "fi", "id", "ms"] {
            XCTAssertEqual(AccentSupport.minLineHeight(forLanguage: code), 1.5, accuracy: 1e-12, code)
        }
    }

    func testRegionsScriptsCaseAndSeparatorsDoNotMatter() {
        for code in ["FR", "Fr", "fr-FR", "fr_FR", "fr-CA", "FR_ca", "fr-Latn-CH", " fr ", "\tfr-BE\n"] {
            XCTAssertEqual(AccentSupport.minLineHeight(forLanguage: code), 1.55, accuracy: 1e-12, code.debugDescription)
        }
        for code in ["pt_BR", "PT-pt", "pt"] {
            XCTAssertEqual(AccentSupport.minLineHeight(forLanguage: code), 1.55, accuracy: 1e-12, code)
        }
        for code in ["vi-VN", "VI_vn", "vi"] {
            XCTAssertEqual(AccentSupport.minLineHeight(forLanguage: code), 1.65, accuracy: 1e-12, code)
        }
        for code in ["pl-PL", "tr_TR", "HU", "cs-CZ", "sk_SK", "hr-HR", "lv-LV", "lt-LT", "et-EE"] {
            XCTAssertEqual(AccentSupport.minLineHeight(forLanguage: code), 1.6, accuracy: 1e-12, code)
        }
        for code in ["en-US", "en_GB", "de-AT", "nb-NO", "sv-SE", "fi-FI", "id-ID", "ms-MY", "nl-BE", "da-DK"] {
            XCTAssertEqual(AccentSupport.minLineHeight(forLanguage: code), 1.5, accuracy: 1e-12, code)
        }
    }

    func testNothingUnknownOrEmptyGetsTheDefault() {
        XCTAssertEqual(AccentSupport.minLineHeight(forLanguage: nil), 1.5, accuracy: 1e-12)
        for code in ["", " ", "-", "_", "und", "zz", "xx-YY", "x", "not a language", "\u{1F600}", "fra", "pol", "vie", "zh-Hans", "ja", "ru", "ar"] {
            XCTAssertEqual(AccentSupport.minLineHeight(forLanguage: code), 1.5, accuracy: 1e-12, code.debugDescription)
        }
    }

    func testTheFloorsOrderByHowTallTheMarksAre() {
        let en = AccentSupport.minLineHeight(forLanguage: "en")
        let fr = AccentSupport.minLineHeight(forLanguage: "fr")
        let pl = AccentSupport.minLineHeight(forLanguage: "pl")
        let vi = AccentSupport.minLineHeight(forLanguage: "vi")
        XCTAssertLessThan(en, fr)
        XCTAssertLessThan(fr, pl)
        XCTAssertLessThan(pl, vi)
        XCTAssertEqual(en, Typo.lineHeight.lowerBound, accuracy: 1e-12, "the default floor is the bottom of the range")
    }

    func testEveryFloorFitsInsideTheLineHeightRange() {
        for (code, floor) in table {
            XCTAssertTrue(Typo.lineHeight.contains(floor), code)
            XCTAssertTrue(Typo.lineHeight.contains(AccentSupport.minLineHeight(forLanguage: code)), code)
        }
    }

    // MARK: lineHeight(_:forLanguage:)

    func testLineHeightIsRaisedToTheFloorAndOtherwiseKept() {
        XCTAssertEqual(AccentSupport.lineHeight(1.5, forLanguage: "vi"), 1.65, accuracy: 1e-12)
        XCTAssertEqual(AccentSupport.lineHeight(1.5, forLanguage: "pl"), 1.6, accuracy: 1e-12)
        XCTAssertEqual(AccentSupport.lineHeight(1.5, forLanguage: "fr"), 1.55, accuracy: 1e-12)
        XCTAssertEqual(AccentSupport.lineHeight(1.5, forLanguage: "en"), 1.5, accuracy: 1e-12)
        XCTAssertEqual(AccentSupport.lineHeight(1.5, forLanguage: nil), 1.5, accuracy: 1e-12)
        // Already tall enough: untouched.
        XCTAssertEqual(AccentSupport.lineHeight(1.7, forLanguage: "fr"), 1.7, accuracy: 1e-12)
        XCTAssertEqual(AccentSupport.lineHeight(1.65, forLanguage: "vi"), 1.65, accuracy: 1e-12)
        XCTAssertEqual(AccentSupport.lineHeight(1.8, forLanguage: "vi"), 1.8, accuracy: 1e-12)
    }

    func testLineHeightIsMaxOfTheSettingAndTheFloorWhenThatIsAllowed() {
        for (code, floor) in table {
            var requested = Typo.lineHeight.lowerBound
            while requested <= Typo.lineHeight.upperBound + 1e-9 {
                let got = AccentSupport.lineHeight(requested, forLanguage: code)
                XCTAssertEqual(got, min(Typo.lineHeight.upperBound, max(requested, floor)), accuracy: 1e-12, "\(code) \(requested)")
                XCTAssertTrue(Typo.lineHeight.contains(got), "\(code) \(requested)")
                XCTAssertGreaterThanOrEqual(got, requested - 1e-12, "never tighter than the user asked")
                XCTAssertGreaterThanOrEqual(got, floor - 1e-12)
                requested += 0.025
            }
        }
    }

    func testLineHeightIsClampedIntoTheTypoRange() {
        for code in ["en", "fr", "pl", "vi"] {
            XCTAssertEqual(AccentSupport.lineHeight(9, forLanguage: code), Typo.lineHeight.upperBound, accuracy: 1e-12, code)
            XCTAssertEqual(AccentSupport.lineHeight(2.0, forLanguage: code), Typo.lineHeight.upperBound, accuracy: 1e-12, code)
            XCTAssertGreaterThanOrEqual(AccentSupport.lineHeight(-3, forLanguage: code),
                                        AccentSupport.minLineHeight(forLanguage: code) - 1e-12, code)
            XCTAssertGreaterThanOrEqual(AccentSupport.lineHeight(0, forLanguage: code), Typo.lineHeight.lowerBound, code)
        }
    }

    func testLineHeightSurvivesNonFiniteInput() {
        for bad in [Double.nan, .infinity, -.infinity] {
            for code in ["en", "fr", "pl", "vi", "zz"] {
                let got = AccentSupport.lineHeight(bad, forLanguage: code)
                XCTAssertTrue(got.isFinite, "\(bad) \(code)")
                XCTAssertTrue(Typo.lineHeight.contains(got), "\(bad) \(code)")
                XCTAssertGreaterThanOrEqual(got, AccentSupport.minLineHeight(forLanguage: code) - 1e-12, "\(bad) \(code)")
            }
        }
    }

    // MARK: Together with the Comfort filter (what the reader and the settings preview draw)

    func testTheFloorAppliesOnTopOfTheFiltersExtraLineHeight() {
        for (code, floor) in table {
            for on in [false, true] {
                var s = ReaderSettings()
                s.lineHeight = 1.5
                s.comfortOn = on
                s.comfort.extraLineHeight = 0.05
                let drawn = AccentSupport.lineHeight(s.effective().lineHeight, forLanguage: code)
                XCTAssertGreaterThanOrEqual(drawn, floor - 1e-12, "\(code) filter \(on)")
                XCTAssertLessThanOrEqual(drawn, Typo.lineHeight.upperBound, "\(code) filter \(on)")
                XCTAssertEqual(drawn, max(on ? 1.55 : 1.5, floor), accuracy: 1e-12, "\(code) filter \(on)")
            }
        }
    }

    func testTheWidestSettingsStillFitEveryLanguage() {
        // The tallest line height the sliders allow, plus the filter's extra, is capped by Typo.lineHeight, and no
        // language needs more than that.
        var s = ReaderSettings()
        s.lineHeight = Typo.lineHeight.upperBound
        s.comfortOn = true
        s.comfort.extraLineHeight = ComfortFilter.extraLineHeightRange.upperBound
        XCTAssertEqual(s.effective().lineHeight, Typo.lineHeight.upperBound, accuracy: 1e-12)
        for (code, _) in table {
            XCTAssertEqual(AccentSupport.lineHeight(s.effective().lineHeight, forLanguage: code), Typo.lineHeight.upperBound, accuracy: 1e-12, code)
        }
        XCTAssertLessThanOrEqual(AccentSupport.minLineHeight(forLanguage: "vi"), Typo.lineHeight.upperBound)
    }
}
