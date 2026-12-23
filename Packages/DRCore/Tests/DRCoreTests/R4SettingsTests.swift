import XCTest
@testable import DRCore

/// CONTRACT-R4 sections 1-3: sizes, matched letter heights, spacing densities, peach, dimmer, speed, highlight.
final class R4SettingsTests: XCTestCase {
    // MARK: Matched letter heights

    func testMeasuredXHeightRatios() {
        // Measured with fontTools from DyslexiaRead/Resources/Fonts (OS/2 sxHeight / unitsPerEm).
        XCTAssertEqual(ReaderFont.atkinson.xHeightRatio, 0.496)
        XCTAssertEqual(ReaderFont.lexend.xHeightRatio, 0.525)
        XCTAssertEqual(ReaderFont.literata.xHeightRatio, 0.507)
        XCTAssertNil(ReaderFont.system.xHeightRatio, "the system font is measured at runtime")
        XCTAssertEqual(ReaderFont.referenceXHeightRatio, ReaderFont.atkinson.xHeightRatio)
    }

    func testEveryFontRendersTheSameXHeightAsAtkinson() {
        for size in [16.0, 21.0, 36.0] {
            for f in ReaderFont.all {
                let ratio = f.xHeightRatio ?? 0.53            // system font: a typical runtime measurement
                let pt = f.matchedPointSize(sizePt: size, measuredXHeightRatio: 0.53)
                XCTAssertEqual(pt * ratio, size * ReaderFont.referenceXHeightRatio, accuracy: 1e-9, "\(f.id) \(size)")
            }
        }
        XCTAssertEqual(ReaderFont.atkinson.matchedPointSize(sizePt: 21), 21, accuracy: 1e-12)
        XCTAssertLessThan(ReaderFont.lexend.matchedPointSize(sizePt: 21), 21, "taller letters draw smaller")
        // Bundled fonts ignore a runtime measurement.
        XCTAssertEqual(ReaderFont.literata.matchedPointSize(sizePt: 21, measuredXHeightRatio: 0.9),
                       ReaderFont.literata.matchedPointSize(sizePt: 21), accuracy: 1e-12)
    }

    func testMatchedPointSizeRejectsBadInput() {
        XCTAssertEqual(ReaderFont.matchedPointSize(sizePt: 21, xHeightRatio: nil), 21)
        XCTAssertEqual(ReaderFont.matchedPointSize(sizePt: 21, xHeightRatio: .nan), 21)
        XCTAssertEqual(ReaderFont.matchedPointSize(sizePt: 21, xHeightRatio: 0), 21)
        XCTAssertEqual(ReaderFont.matchedPointSize(sizePt: 21, xHeightRatio: 5), 21)
        XCTAssertEqual(ReaderFont.system.matchedPointSize(sizePt: 21), 21, "no measurement: unchanged")
        XCTAssertEqual(ReaderFont.matchedPointSize(sizePt: .nan, xHeightRatio: 0.5), 16 * 0.496 / 0.5, accuracy: 1e-12)
        XCTAssertEqual(ReaderFont.matchedPointSize(sizePt: -4, xHeightRatio: nil), 16)
    }

    /// Reads OS/2 sxHeight and head unitsPerEm from the bundled TTFs so the constants cannot drift from the files.
    func testConstantsMatchTheBundledFontFiles() throws {
        let fonts = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("DyslexiaRead/Resources/Fonts")
        var checked = 0
        for f in ReaderFont.all {
            guard case .bundled = f.source, let name = f.regular, let ratio = f.xHeightRatio else { continue }
            let files = ["ttf", "otf"].map { fonts.appendingPathComponent("\(name).\($0)") }
            let data = try XCTUnwrap(files.lazy.compactMap { try? Data(contentsOf: $0) }.first, "font file not found: \(name)")
            checked += 1
            let bytes = [UInt8](data)
            func u16(_ o: Int) -> Int { Int(bytes[o]) << 8 | Int(bytes[o + 1]) }
            func u32(_ o: Int) -> Int { u16(o) << 16 | u16(o + 2) }
            var tables: [String: Int] = [:]
            for i in 0..<u16(4) {
                let rec = 12 + 16 * i
                let tag = String(decoding: bytes[rec..<rec + 4], as: UTF8.self)
                tables[tag] = u32(rec + 8)
            }
            let head = try XCTUnwrap(tables["head"]), os2 = try XCTUnwrap(tables["OS/2"])
            XCTAssertGreaterThanOrEqual(u16(os2), 2, "OS/2 version with sxHeight")
            let measured = Double(u16(os2 + 86)) / Double(u16(head + 18))
            if f.id == ReaderFont.comicRelief.id {
                // Its table says 0.5396, but the "x" is drawn 0.5125 em tall. The drawn height counts (docs/FONTS.md).
                XCTAssertEqual(measured, 0.5396, accuracy: 0.001, name)
            } else {
                XCTAssertEqual(measured, ratio, accuracy: 1e-9, name)
            }
        }
        XCTAssertEqual(checked, 9, "every bundled font")
    }

    // MARK: Sizes and ranges

    func testSizeDefaultAndRange() {
        XCTAssertEqual(ReaderSettings().sizePt, 21)
        var s = ReaderSettings()
        s.sizePt = 36; s.sanitize(); XCTAssertEqual(s.sizePt, 36)
        s.sizePt = 37; s.sanitize(); XCTAssertEqual(s.sizePt, 36)
    }

    func testLetterSpacingCapAndOldSavesClamp() throws {
        XCTAssertEqual(Typo.letterEm.upperBound, 0.18)
        let s = try JSONDecoder().decode(ReaderSettings.self, from: Data(#"{"letterEm":0.2}"#.utf8))
        XCTAssertEqual(s.letterEm, 0.18, accuracy: 1e-12)
        XCTAssertGreaterThanOrEqual(Typo.wordToLetterRatio(letterEm: 0.18), 3.5)
    }

    func testParagraphSpacingAndDimmerClamp() {
        var s = ReaderSettings()
        s.paragraphSpacing = 9; s.dimmer = 3; s.sanitize()
        XCTAssertEqual(s.paragraphSpacing, 2.0); XCTAssertEqual(s.dimmer, 0.6)
        s.paragraphSpacing = 0.1; s.dimmer = -1; s.sanitize()
        XCTAssertEqual(s.paragraphSpacing, 0.5); XCTAssertEqual(s.dimmer, 0)
        s.paragraphSpacing = .nan; s.dimmer = .nan; s.sanitize()
        XCTAssertEqual(s.paragraphSpacing, 1.2); XCTAssertEqual(s.dimmer, 0)
        XCTAssertEqual(ReaderSettings().dimmer, 0, "dimmer off by default")
    }

    func testSpeechRateSnapsToFiveHundredths() {
        var s = ReaderSettings()
        for (input, expected) in [(1.03, 1.05), (1.12, 1.1), (1.05, 1.05), (0.72, 0.7), (1.98, 2.0), (1.274, 1.25), (5.0, 2.0)] {
            s.ttsRate = input; s.sanitize()
            XCTAssertEqual(s.ttsRate, expected, "input \(input)")    // exact equality with the literal
        }
        // Every step of the range survives sanitize unchanged.
        for step in 0...26 {
            var t = ReaderSettings()
            t.ttsRate = ReaderSettings.snapRate(0.7 + Double(step) * 0.05)
            let before = t.ttsRate
            t.sanitize()
            XCTAssertEqual(t.ttsRate, before)
        }
    }

    func testOneWordWPMClamp() {
        var s = ReaderSettings()
        XCTAssertEqual(s.oneWordWPM, 220)
        s.oneWordWPM = 1000; s.sanitize(); XCTAssertEqual(s.oneWordWPM, 280)
        s.oneWordWPM = 10; s.sanitize(); XCTAssertEqual(s.oneWordWPM, 180)
    }

    func testNewSwitchDefaults() {
        let s = ReaderSettings()
        XCTAssertEqual(s.highlightMode, .sentenceAndWord)
        XCTAssertTrue(s.recapEnabled)
        XCTAssertFalse(s.restReminder, "rest reminder is opt-in")
        XCTAssertFalse(s.labOneWord)
        XCTAssertFalse(s.labBoldStarts)
    }

    // MARK: Highlight mode

    func testHighlightModeFlags() {
        XCTAssertEqual(HighlightMode.allCases, [.sentenceAndWord, .word, .sentence, .off])
        XCTAssertEqual(HighlightMode.allCases.map(\.showsSentence), [true, false, true, false])
        XCTAssertEqual(HighlightMode.allCases.map(\.showsWord), [true, true, false, false])
    }

    // MARK: Spacing densities

    func testDensityValuesMatchTheContract() {
        XCTAssertEqual(SpacingDensity.allCases, [.compact, .open, .relaxed])
        XCTAssertEqual(SpacingDensity.allCases.map(\.letterEm), [0.02, 0.04, 0.06])
        XCTAssertEqual(SpacingDensity.allCases.map(\.lineHeight), [1.5, 1.55, 1.65])
        XCTAssertEqual(SpacingDensity.allCases.map(\.paragraphSpacing), [0.6, 0.9, 1.2])
        XCTAssertEqual(SpacingDensity.firstRunDefault, .relaxed)
        for d in SpacingDensity.allCases {
            XCTAssertTrue(Typo.letterEm.contains(d.letterEm))
            XCTAssertTrue(Typo.lineHeight.contains(d.lineHeight))
            XCTAssertTrue(Typo.paragraphSpacing.contains(d.paragraphSpacing))
        }
    }

    func testApplyingADensityChangesOnlyTheThreeSpacings() {
        var s = ReaderSettings()
        s.sizePt = 30; s.themeId = "peach"; s.cpl = 38; s.ttsRate = 1.5
        for d in SpacingDensity.allCases {
            let r = s.applying(d)
            XCTAssertEqual(r.spacingDensity, d)
            XCTAssertEqual(r.letterEm, d.letterEm); XCTAssertEqual(r.lineHeight, d.lineHeight)
            XCTAssertEqual(r.paragraphSpacing, d.paragraphSpacing)
            XCTAssertEqual(r.sizePt, 30); XCTAssertEqual(r.themeId, "peach"); XCTAssertEqual(r.cpl, 38); XCTAssertEqual(r.ttsRate, 1.5)
        }
        var custom = ReaderSettings()
        custom.letterEm = 0.1
        XCTAssertNil(custom.spacingDensity)
    }

    func testFirstRunMatchesBalancedSoOnboardingShowsItSelected() {
        let s = ReaderSettings()
        XCTAssertEqual(s.spacingDensity, .relaxed)
        XCTAssertEqual(Preset.balanced.applied(to: s), s)
    }

    // MARK: Peach and the sentence band

    func testPeachTheme() {
        let t = Theme.peach
        XCTAssertEqual(t.bg, 0xF2DCC2); XCTAssertEqual(t.text, 0x1C1B18); XCTAssertFalse(t.dark)
        XCTAssertEqual(t.name, "Peach")
        XCTAssertEqual(Theme.all.map(\.id), ["creamWhite", "cream", "oat", "peach", "softDark", "warmDark"])
        XCTAssertGreaterThanOrEqual(Contrast.ratio(t.text, t.bg), 7)
        for p in PageRules.labelledPairs(t) {
            XCTAssertGreaterThanOrEqual(Contrast.ratio(p.fg, p.bg), 4.5, p.name)
        }
        XCTAssertEqual(PageRules.violations(t, base: t), [])
        XCTAssertGreaterThan(t.maxDimAlpha, 0.3, "the focus band can still dim")
    }

    func testPeachSurvivesTheDefaultComfortFilter() {
        var s = ReaderSettings()
        s.themeId = "peach"; s.comfortOn = true
        let drawn = s.effectiveTheme
        PageRules.assertFine(drawn, base: .peach, "peach + default comfort filter")
    }

    func testSentenceBandKeepsTextReadableOnEveryPage() {
        var pages = Theme.all
        for t in Theme.all { pages.append(t.applying(ComfortFilter())) }
        for t in pages {
            let band = t.sentenceBand
            XCTAssertGreaterThanOrEqual(Contrast.ratio(t.text, band), 4.5, t.id)
            XCTAssertNotEqual(band, t.bg, "\(t.id): the band must be visible")
        }
    }

    // MARK: Codable

    func testNewFieldsRoundTrip() throws {
        var s = ReaderSettings()
        s.paragraphSpacing = 1.7; s.dimmer = 0.4; s.highlightMode = .sentence; s.recapEnabled = false
        s.restReminder = true; s.labOneWord = true; s.oneWordWPM = 250; s.labBoldStarts = true; s.ttsRate = 1.75
        let back = try JSONDecoder().decode(ReaderSettings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back, s)
    }

    func testDamagedNewFieldsKeepDefaults() throws {
        let json = #"{"dimmer":"dark","highlightMode":"sparkle","recapEnabled":3,"oneWordWPM":"fast","paragraphSpacing":7,"sizePt":22}"#
        let s = try JSONDecoder().decode(ReaderSettings.self, from: Data(json.utf8))
        XCTAssertEqual(s.dimmer, 0)
        XCTAssertEqual(s.highlightMode, .sentenceAndWord)
        XCTAssertTrue(s.recapEnabled)
        XCTAssertEqual(s.oneWordWPM, 220)
        XCTAssertEqual(s.paragraphSpacing, 2.0, "out of range is clamped")
        XCTAssertEqual(s.sizePt, 22)
    }

    func testRound3SavesKeepTheirLookAndGetTheLegacyParagraphGap() throws {
        let json = #"{"themeId":"oat","sizePt":18,"letterEm":0.05,"lineHeight":1.6,"ttsRate":1.4,"onboarded":true}"#
        let s = try JSONDecoder().decode(ReaderSettings.self, from: Data(json.utf8))
        XCTAssertEqual(s.sizePt, 18); XCTAssertEqual(s.letterEm, 0.05); XCTAssertEqual(s.lineHeight, 1.6)
        XCTAssertEqual(s.paragraphSpacing, 1.0)
        XCTAssertEqual(s.ttsRate, 1.4)
        XCTAssertEqual(s.highlightMode, .sentenceAndWord)
        XCTAssertFalse(s.restReminder)
    }

    // MARK: Comfort filter switches Labs off

    func testComfortFilterDisablesLabsWithoutTouchingStoredSettings() {
        var s = ReaderSettings()
        s.labOneWord = true; s.labBoldStarts = true
        XCTAssertTrue(s.effective().labOneWord)
        XCTAssertTrue(s.effective().labBoldStarts)
        s.comfortOn = true
        XCTAssertFalse(s.effective().labOneWord)
        XCTAssertFalse(s.effective().labBoldStarts)
        XCTAssertTrue(s.labOneWord, "stored choice kept")
        XCTAssertEqual(s.effective().effective(), s.effective())
    }

    func testPresetsKeepTheNewSwitches() {
        var s = ReaderSettings()
        s.dimmer = 0.3; s.highlightMode = .word; s.recapEnabled = false; s.restReminder = true
        s.labOneWord = true; s.oneWordWPM = 260; s.labBoldStarts = true
        for p in Preset.all {
            let r = p.applied(to: s)
            XCTAssertEqual(r.dimmer, 0.3); XCTAssertEqual(r.highlightMode, .word); XCTAssertFalse(r.recapEnabled)
            XCTAssertTrue(r.restReminder); XCTAssertTrue(r.labOneWord); XCTAssertEqual(r.oneWordWPM, 260)
            XCTAssertTrue(r.labBoldStarts)
            XCTAssertTrue(Typo.paragraphSpacing.contains(r.paragraphSpacing))
        }
    }

    // MARK: Back 5 s

    func testGoingBackFiveSeconds() {
        let durations = Array(repeating: 0.4, count: 50)
        XCTAssertEqual(SpeechPlan.wordIndex(goingBack: 5, from: 30, durations: durations), 17)
        XCTAssertEqual(SpeechPlan.wordIndex(goingBack: 5, from: 3, durations: durations), 0)
        XCTAssertEqual(SpeechPlan.wordIndex(goingBack: 0, from: 30, durations: durations), 30)
        XCTAssertEqual(SpeechPlan.wordIndex(goingBack: 5, from: 99, durations: durations), 36)
        XCTAssertEqual(SpeechPlan.wordIndex(goingBack: 5, from: 4, durations: []), 4)
        let est = SpeechPlan.estimatedDurations(words: Array(repeating: "word", count: 40), rate: 1)
        let back = SpeechPlan.wordIndex(goingBack: 5, from: 39, durations: est)
        XCTAssertEqual(est[back..<39].reduce(0, +), 5, accuracy: est[back])
    }
}
