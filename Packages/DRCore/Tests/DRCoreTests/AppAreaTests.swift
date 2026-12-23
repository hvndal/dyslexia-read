import XCTest
@testable import DRCore

/// The area colours must stay readable on every page a person can set up.
final class AppAreaTests: XCTestCase {
    /// Every page: six themes, and each of them under a wide spread of Comfort settings.
    private static let pages: [(String, Theme)] = {
        var out: [(String, Theme)] = Theme.all.map { ($0.id, $0) }
        for theme in Theme.all {
            for tint in ComfortTint.allCases {
                for strength in stride(from: 0.0, through: 0.35, by: 0.05) {
                    for dim in stride(from: 0.0, through: 0.25, by: 0.05) {
                        var filter = ComfortFilter()
                        filter.tint = tint
                        filter.tintStrength = strength
                        filter.dim = dim
                        out.append(("\(theme.id) \(tint) \(strength) \(dim)", theme.applying(filter)))
                    }
                }
            }
        }
        return out
    }()

    func testInkAndTintAreReadableEverywhere() {
        var bad: [String] = []
        func need(_ a: UInt32, _ b: UInt32, _ least: Double, _ what: String, _ label: String) {
            let ratio = Contrast.ratio(a, b)
            if ratio < least { bad.append("\(what) \(ratio): \(label)") }
        }
        for (name, page) in Self.pages {
            for area in AppArea.allCases {
                for strength in AreaColorStrength.allCases {
                    let ink = page.areaInk(area, strength), tint = page.areaTint(area, strength)
                    let label = "\(name) \(area) \(strength)"
                    need(ink, page.bg, 4.5, "ink on page", label)
                    need(ink, page.surface, 4.5, "ink on panel", label)
                    need(ink, tint, 4.5, "ink on tint", label)
                    need(page.onArea(area, strength), page.areaFill(area, strength), 4.5, "words on fill", label)
                    need(page.text, tint, Theme.minTextOnTint, "text on tint", label)
                    need(page.muted(on: tint), tint, 4.5, "small words on tint", label)
                }
            }
        }
        XCTAssertEqual(bad.count, 0, bad.prefix(5).joined(separator: "\n"))
    }

    func testMutedIsOnlyChangedWhereItMustBe() {
        for theme in Theme.all {
            XCTAssertEqual(theme.muted(on: theme.bg), theme.muted, theme.id)
            XCTAssertEqual(theme.muted(on: theme.surface), theme.muted, theme.id)
        }
        XCTAssertNotEqual(Theme.warmDark.muted(on: Theme.warmDark.areaTint(.read)), Theme.warmDark.muted)
    }

    func testTheDesignedColoursAreUsedUnchangedOnThePlainPages() {
        XCTAssertEqual(Theme.creamWhite.areaInk(.library), 0x045D69)
        XCTAssertEqual(Theme.creamWhite.areaTint(.library), 0xD3EAE9)
        XCTAssertEqual(Theme.creamWhite.areaInk(.study), 0x652152)
        XCTAssertEqual(Theme.softDark.areaTint(.study), 0x4C3843)
        XCTAssertEqual(Theme.softDark.areaInk(.tryout), 0xE3AA96)
        for theme in Theme.all { XCTAssertEqual(theme.areaInk(.read), theme.accent, theme.id) }
    }

    func testOffIsTheLookOfVersion11() {
        for theme in Theme.all {
            for area in AppArea.allCases {
                XCTAssertEqual(theme.areaInk(area, .off), theme.accent)
                XCTAssertEqual(theme.areaTint(area, .off), theme.surface)
                XCTAssertEqual(theme.areaFill(area, .off), theme.accent)
                XCTAssertEqual(theme.onArea(area, .off), theme.accentText)
            }
        }
    }

    func testTheTintsCanBeToldFromThePage() {
        // Not a readability rule: a card must be visible as a card.
        for theme in Theme.all {
            for area in AppArea.allCases {
                XCTAssertGreaterThan(Contrast.ratio(theme.areaTint(area), theme.bg), 1.08, "\(theme.id) \(area)")
            }
        }
    }

    func testClothCoversAreReadable() {
        for theme in Theme.all {
            for area in AppArea.allCases {
                XCTAssertGreaterThanOrEqual(Contrast.ratio(theme.coverText, theme.areaCover(area)), 4.5, "\(theme.id) \(area)")
            }
        }
    }

    func testWordsOnGlassKeepFiveToOneOverAnyCover() {
        for (name, page) in Self.pages {
            for content in [UInt32(0x000000), 0xFFFFFF] {
                XCTAssertGreaterThanOrEqual(Contrast.ratio(page.text, page.chromePlate(over: content)), 5, name)
            }
        }
    }
}
