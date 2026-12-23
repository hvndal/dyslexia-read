import XCTest
@testable import DRCore

final class SettingsTests: XCTestCase {
    // MARK: Defaults

    func testDefaultsMatchTheContract() {
        let s = ReaderSettings()
        XCTAssertEqual(s.themeId, "creamWhite")
        XCTAssertEqual(s.fontId, "atkinson")
        XCTAssertEqual(s.sizePt, 21)                               // CONTRACT-R4 section 1
        XCTAssertEqual(s.cpl, 45)
        XCTAssertEqual(s.letterEm, 0.06, accuracy: 1e-12)          // first run = relaxed density
        XCTAssertEqual(s.lineHeight, 1.65, accuracy: 1e-12)
        XCTAssertEqual(s.paragraphSpacing, 1.2, accuracy: 1e-12)
        XCTAssertEqual(s.spacingDensity, .relaxed)
        XCTAssertEqual(s.ruler, .grey)
        XCTAssertEqual(s.lightboxDim, 0.35, accuracy: 1e-12)
        XCTAssertFalse(s.marginGuide)
        XCTAssertFalse(s.grain)
        XCTAssertEqual(s.grainOpacity, 0.03, accuracy: 1e-12)
        XCTAssertEqual(s.ttsRate, 1.0, accuracy: 1e-12)
        XCTAssertNil(s.voiceId)
        XCTAssertFalse(s.onboarded)
        XCTAssertTrue(s.glassChrome)
        XCTAssertEqual(s.theme, Theme.creamWhite)
        XCTAssertFalse(s.comfortOn)
        XCTAssertEqual(s.comfort, ComfortFilter())
    }

    func testDefaultsAreAlreadySane() {
        var s = ReaderSettings()
        let before = s
        s.sanitize()
        XCTAssertEqual(s, before)
        XCTAssertLessThanOrEqual(s.lightboxDim, s.theme.maxDimAlpha)
    }

    // MARK: Sanitize

    func testSanitizeClampsEveryFieldHigh() {
        var s = ReaderSettings()
        s.sizePt = 500; s.cpl = 900; s.letterEm = 4; s.lineHeight = 9
        s.lightboxDim = 5; s.grainOpacity = 1; s.ttsRate = 10
        s.sanitize()
        XCTAssertEqual(s.sizePt, 36)
        XCTAssertEqual(s.cpl, 60)
        XCTAssertEqual(s.letterEm, 0.18, accuracy: 1e-12)
        XCTAssertEqual(s.lineHeight, 1.8, accuracy: 1e-12)
        XCTAssertEqual(s.lightboxDim, s.theme.maxDimAlpha, accuracy: 1e-12)
        XCTAssertEqual(s.grainOpacity, 0.05, accuracy: 1e-12)
        XCTAssertEqual(s.ttsRate, 2.0, accuracy: 1e-12)
    }

    func testSanitizeClampsEveryFieldLow() {
        var s = ReaderSettings()
        s.sizePt = -3; s.cpl = 0; s.letterEm = -1; s.lineHeight = 0
        s.lightboxDim = -2; s.grainOpacity = 0; s.ttsRate = 0
        s.sanitize()
        XCTAssertEqual(s.sizePt, 16)
        XCTAssertEqual(s.cpl, 25)
        XCTAssertEqual(s.letterEm, 0.02, accuracy: 1e-12)
        XCTAssertEqual(s.lineHeight, 1.5, accuracy: 1e-12)
        XCTAssertEqual(s.lightboxDim, 0.10, accuracy: 1e-12)
        XCTAssertEqual(s.grainOpacity, 0.02, accuracy: 1e-12)
        XCTAssertEqual(s.ttsRate, 0.7, accuracy: 1e-12)
    }

    func testSanitizeReplacesNonFiniteNumbersWithDefaults() {
        var s = ReaderSettings()
        s.letterEm = .nan; s.lineHeight = .infinity; s.lightboxDim = .nan; s.grainOpacity = -.infinity; s.ttsRate = .nan
        s.sanitize()
        XCTAssertEqual(s.letterEm, 0.06, accuracy: 1e-12)
        XCTAssertEqual(s.lineHeight, 1.65, accuracy: 1e-12)
        XCTAssertEqual(s.lightboxDim, 0.35, accuracy: 1e-12)
        XCTAssertEqual(s.grainOpacity, 0.03, accuracy: 1e-12)
        XCTAssertEqual(s.ttsRate, 1.0, accuracy: 1e-12)
    }

    func testUnknownThemeAndFontFallBack() {
        var s = ReaderSettings()
        s.themeId = "neon"; s.fontId = "comic"
        s.sanitize()
        XCTAssertEqual(s.themeId, "creamWhite", "an unknown page falls back to the default page")
        XCTAssertEqual(s.fontId, "atkinson")
    }

    func testEmptyVoiceIdBecomesNil() {
        var s = ReaderSettings()
        s.voiceId = ""
        s.sanitize()
        XCTAssertNil(s.voiceId)
        s.voiceId = "com.apple.voice.compact.en-US.Samantha"
        s.sanitize()
        XCTAssertEqual(s.voiceId, "com.apple.voice.compact.en-US.Samantha")
    }

    func testSanitizeIsIdempotent() {
        var s = ReaderSettings()
        s.sizePt = 99; s.letterEm = 7; s.themeId = "x"; s.lightboxDim = 3
        s.sanitize()
        let once = s
        s.sanitize()
        XCTAssertEqual(s, once)
    }

    // MARK: Dim cap

    func testDimIsCappedAtAllTimesIncludingAfterThemeChanges() {
        for theme in Theme.all {
            var s = ReaderSettings()
            s.themeId = theme.id
            s.lightboxDim = 0.99
            XCTAssertLessThanOrEqual(s.lightboxDim, theme.maxDimAlpha, "assigning dim on \(theme.id)")
            // Now swap to every other theme without calling sanitize: the cap follows the new theme.
            for other in Theme.all {
                s.lightboxDim = 0.99
                s.themeId = other.id
                XCTAssertLessThanOrEqual(s.lightboxDim, other.maxDimAlpha, "\(theme.id) -> \(other.id)")
            }
        }
    }

    func testDimCapHoldsAcrossAGridOfValuesAndThemes() {
        for theme in Theme.all {
            var d = -0.5
            while d <= 1.5 {
                var s = ReaderSettings()
                s.themeId = theme.id
                s.lightboxDim = d
                s.sanitize()
                XCTAssertLessThanOrEqual(s.lightboxDim, theme.maxDimAlpha, "\(theme.id) dim \(d)")
                XCTAssertGreaterThanOrEqual(s.lightboxDim, min(0.10, theme.maxDimAlpha), "\(theme.id) dim \(d)")
                // The cap is what keeps the dimmed text readable.
                let dimmed = Contrast.mix(theme.bg, theme.text, alpha: s.lightboxDim)
                XCTAssertGreaterThanOrEqual(Contrast.ratio(dimmed, theme.bg), 4.5, "\(theme.id) dim \(d)")
                d += 0.05
            }
        }
    }

    // MARK: Codable

    func testCodableRoundTrip() throws {
        var s = ReaderSettings()
        s.themeId = "warmDark"; s.fontId = "lexend"; s.sizePt = 24; s.cpl = 33; s.letterEm = 0.07
        s.lineHeight = 1.55; s.ruler = .lightbox; s.lightboxDim = 0.3; s.marginGuide = true
        s.grain = true; s.grainOpacity = 0.04; s.ttsRate = 1.2; s.voiceId = "v.id"; s.onboarded = true
        s.glassChrome = false
        let data = try JSONEncoder().encode(s)
        let back = try JSONDecoder().decode(ReaderSettings.self, from: data)
        XCTAssertEqual(back, s)
        XCTAssertFalse(back.glassChrome)
    }

    func testDecodingEmptyObjectGivesDefaults() throws {
        let s = try JSONDecoder().decode(ReaderSettings.self, from: Data("{}".utf8))
        // A save without a paragraph gap predates CONTRACT-R4 and keeps the contract default 1.0 line
        // (a fresh install starts relaxed, 1.2). Everything else is the default.
        var expected = ReaderSettings()
        expected.paragraphSpacing = ReaderSettings.legacyParagraphSpacing
        XCTAssertEqual(s, expected)
        XCTAssertEqual(s.paragraphSpacing, 1.0, accuracy: 1e-12)
    }

    func testDecodingKeepsKnownKeysAndDefaultsMissingOnes() throws {
        let json = #"{"themeId":"softDark","sizePt":24,"futureFeature":{"a":1},"onboarded":true}"#
        let s = try JSONDecoder().decode(ReaderSettings.self, from: Data(json.utf8))
        XCTAssertEqual(s.themeId, "softDark")
        XCTAssertEqual(s.sizePt, 24)
        XCTAssertTrue(s.onboarded)
        XCTAssertEqual(s.cpl, 45)            // missing -> default
        XCTAssertEqual(s.fontId, "atkinson")
        XCTAssertEqual(s.ruler, .grey)
    }

    func testDecodingDamagedValuesKeepsTheOthers() throws {
        let json = #"{"sizePt":"huge","ruler":"sparkle","cpl":38,"themeId":"ghost","ttsRate":"fast"}"#
        let s = try JSONDecoder().decode(ReaderSettings.self, from: Data(json.utf8))
        XCTAssertEqual(s.sizePt, 21)         // wrong type -> default
        XCTAssertEqual(s.ruler, .grey)       // unknown enum case -> default
        XCTAssertEqual(s.cpl, 38)            // good value survives
        XCTAssertEqual(s.themeId, "creamWhite")   // unknown theme -> fallback
        XCTAssertEqual(s.ttsRate, 1.0, accuracy: 1e-12)
    }

    func testDecodingSanitizesOutOfRangeValues() throws {
        let json = #"{"sizePt":999,"letterEm":5,"lightboxDim":0.99,"themeId":"softDark"}"#
        let s = try JSONDecoder().decode(ReaderSettings.self, from: Data(json.utf8))
        XCTAssertEqual(s.sizePt, 36)
        XCTAssertEqual(s.letterEm, 0.18, accuracy: 1e-12)
        XCTAssertLessThanOrEqual(s.lightboxDim, Theme.softDark.maxDimAlpha)
    }

    func testDecodingANonObjectGivesDefaults() throws {
        let s = try JSONDecoder().decode(ReaderSettings.self, from: Data("[1,2,3]".utf8))
        XCTAssertEqual(s, ReaderSettings())
    }

    // MARK: glassChrome (CONTRACT-R2 section 2)

    func testGlassChromeDefaultsToOn() {
        XCTAssertTrue(ReaderSettings().glassChrome)
    }

    func testGlassChromeIsPartOfEquality() {
        var a = ReaderSettings()
        let b = a
        XCTAssertEqual(a, b)
        a.glassChrome = false
        XCTAssertNotEqual(a, b)
    }

    func testSanitizeLeavesGlassChromeAlone() {
        for value in [true, false] {
            var s = ReaderSettings()
            s.glassChrome = value
            s.sizePt = 999; s.themeId = "ghost"   // other fields get clamped around it
            s.sanitize()
            XCTAssertEqual(s.glassChrome, value)
        }
    }

    func testGlassChromeIsEncodedUnderItsOwnKey() throws {
        var s = ReaderSettings()
        s.glassChrome = false
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(s)) as? [String: Any]
        XCTAssertEqual(object?["glassChrome"] as? Bool, false)
    }

    func testSettingsSavedBeforeGlassChromeExistedDecodeWithItOn() throws {
        // A v1 file written by the first release has no glassChrome key. It must open with the default (on)
        // and keep every other saved value.
        let json = #"{"themeId":"warmDark","fontId":"lexend","sizePt":24,"cpl":38,"letterEm":0.07,"lineHeight":1.55,"ruler":"underline","lightboxDim":0.3,"marginGuide":true,"grain":true,"grainOpacity":0.04,"ttsRate":1.2,"voiceId":"v.id","onboarded":true}"#
        let s = try JSONDecoder().decode(ReaderSettings.self, from: Data(json.utf8))
        XCTAssertTrue(s.glassChrome)
        XCTAssertEqual(s.themeId, "warmDark")
        XCTAssertEqual(s.fontId, "lexend")
        XCTAssertEqual(s.sizePt, 24)
        XCTAssertEqual(s.cpl, 38)
        XCTAssertEqual(s.ruler, .underline)
        XCTAssertEqual(s.voiceId, "v.id")
        XCTAssertTrue(s.onboarded)
    }

    func testExplicitFalseSurvivesDecoding() throws {
        let s = try JSONDecoder().decode(ReaderSettings.self, from: Data(#"{"glassChrome":false,"sizePt":22}"#.utf8))
        XCTAssertFalse(s.glassChrome)
        XCTAssertEqual(s.sizePt, 22)
    }

    func testDamagedGlassChromeValueFallsBackToDefaultAndKeepsTheOthers() throws {
        for bad in [#""yes""#, "7", "null", "[true]", #"{"a":1}"#] {
            let json = #"{"glassChrome":"# + bad + #","cpl":33}"#
            let s = try JSONDecoder().decode(ReaderSettings.self, from: Data(json.utf8))
            XCTAssertTrue(s.glassChrome, "bad value \(bad)")
            XCTAssertEqual(s.cpl, 33, "bad value \(bad)")
        }
    }

    func testGlassChromeSurvivesSaveAndLoad() {
        let (defaults, suite) = freshDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        var s = ReaderSettings()
        s.glassChrome = false
        s.save(defaults)
        XCTAssertFalse(ReaderSettings.load(defaults).glassChrome)
        s.glassChrome = true
        s.save(defaults)
        XCTAssertTrue(ReaderSettings.load(defaults).glassChrome)
    }

    func testPresetsKeepTheGlassChoice() {
        for p in Preset.all {
            var off = ReaderSettings()
            off.glassChrome = false
            XCTAssertFalse(p.applied(to: off).glassChrome, p.id)
            var on = ReaderSettings()
            on.glassChrome = true
            // CONTRACT-R5 section 2.4: "Light-sensitive" alone turns glass off.
            XCTAssertEqual(p.applied(to: on).glassChrome, p.id != "light", p.id)
        }
    }

    // MARK: Theme changes re-clamp the dim (CONTRACT-R2 section 3)

    func testChangingThemeReclampsLightboxDimToTheNewThemesCap() {
        // For every ordered pair of themes: put the dim at the old theme's cap, switch, and the dim may
        // never exceed the new theme's cap. When the new cap is lower the dim lands exactly on it.
        for from in Theme.all {
            for to in Theme.all {
                var s = ReaderSettings()
                s.themeId = from.id
                s.lightboxDim = from.maxDimAlpha
                XCTAssertEqual(s.lightboxDim, from.maxDimAlpha, accuracy: 1e-12, "\(from.id) holds its own cap")
                s.themeId = to.id
                XCTAssertLessThanOrEqual(s.lightboxDim, to.maxDimAlpha, "\(from.id) -> \(to.id)")
                XCTAssertEqual(s.lightboxDim, min(from.maxDimAlpha, to.maxDimAlpha), accuracy: 1e-12, "\(from.id) -> \(to.id)")
                // And the clamped dim still keeps dimmed text readable on the new page.
                let dimmed = Contrast.mix(to.bg, to.text, alpha: s.lightboxDim)
                XCTAssertGreaterThanOrEqual(Contrast.ratio(dimmed, to.bg), 4.5, "\(from.id) -> \(to.id)")
            }
        }
    }

    func testChangingToAnotherThemeNeverRaisesTheDim() {
        for from in Theme.all {
            for to in Theme.all {
                var s = ReaderSettings()
                s.themeId = from.id
                s.lightboxDim = 0.2
                s.themeId = to.id
                XCTAssertEqual(s.lightboxDim, 0.2, accuracy: 1e-12, "\(from.id) -> \(to.id) leaves a low dim alone")
            }
        }
    }

    func testReassigningTheSameThemeKeepsTheDim() {
        var s = ReaderSettings()
        s.themeId = "oat"
        s.lightboxDim = 0.3
        s.themeId = "oat"
        XCTAssertEqual(s.lightboxDim, 0.3, accuracy: 1e-12)
    }

    func testOatIsAValidThemeIdAndSurvivesSanitizeAndRoundTrip() throws {
        var s = ReaderSettings()
        s.themeId = "oat"
        s.sanitize()
        XCTAssertEqual(s.themeId, "oat")
        XCTAssertEqual(s.theme, Theme.oat)
        let back = try JSONDecoder().decode(ReaderSettings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back.themeId, "oat")
        XCTAssertEqual(back, s)
    }

    func testDecodingKeepsTheDimCapOfTheDecodedTheme() throws {
        // dim is decoded after the theme, so a big saved dim is capped by the saved theme's limit.
        for theme in Theme.all {
            let json = #"{"themeId":"\#(theme.id)","lightboxDim":0.99}"#
            let s = try JSONDecoder().decode(ReaderSettings.self, from: Data(json.utf8))
            XCTAssertEqual(s.lightboxDim, theme.maxDimAlpha, accuracy: 1e-12, theme.id)
        }
    }

    // MARK: UserDefaults

    private func freshDefaults() -> (UserDefaults, String) {
        let suite = "DRCoreTests.\(UUID().uuidString)"
        return (UserDefaults(suiteName: suite)!, suite)
    }

    func testSaveThenLoad() {
        let (defaults, suite) = freshDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        var s = ReaderSettings()
        s.themeId = "softDark"; s.sizePt = 26; s.voiceId = "abc"; s.onboarded = true
        s.save(defaults)
        XCTAssertEqual(ReaderSettings.load(defaults), s)
    }

    func testLoadWithNothingSavedGivesDefaults() {
        let (defaults, suite) = freshDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertEqual(ReaderSettings.load(defaults), ReaderSettings())
    }

    func testLoadWithGarbageGivesDefaultsAndDoesNotCrash() {
        let (defaults, suite) = freshDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(Data("not json at all".utf8), forKey: ReaderSettings.storageKey)
        XCTAssertEqual(ReaderSettings.load(defaults), ReaderSettings())
    }

    func testLoadSanitizesHandEditedValues() {
        let (defaults, suite) = freshDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(Data(#"{"cpl":2,"sizePt":1}"#.utf8), forKey: ReaderSettings.storageKey)
        let s = ReaderSettings.load(defaults)
        XCTAssertEqual(s.cpl, 25)
        XCTAssertEqual(s.sizePt, 16)
    }

    // MARK: Presets

    func testPresetList() {
        XCTAssertEqual(Preset.all.map(\.id), ["balanced", "light", "narrow"])
        XCTAssertEqual(Preset.all.map(\.name), ["Balanced", "Light-sensitive", "Narrow focus"])
        for p in Preset.all {
            XCTAssertFalse(p.blurb.isEmpty)
        }
    }

    func testEveryPresetProducesValidSettings() {
        for p in Preset.all {
            let s = p.applied(to: ReaderSettings())
            var again = s
            again.sanitize()
            XCTAssertEqual(s, again, p.id)
            XCTAssertLessThanOrEqual(s.lightboxDim, s.theme.maxDimAlpha, p.id)
            XCTAssertTrue(Typo.cpl.contains(s.cpl), p.id)
            XCTAssertTrue(Typo.sizePt.contains(s.sizePt), p.id)
            XCTAssertTrue(Typo.letterEm.contains(s.letterEm), p.id)
            XCTAssertTrue(Typo.lineHeight.contains(s.lineHeight), p.id)
            XCTAssertFalse(s.grain, p.id)
        }
    }

    func testPresetThemesFollowRevision2() {
        XCTAssertEqual(Preset.balanced.applied(to: ReaderSettings()).themeId, "creamWhite")
        XCTAssertEqual(Preset.light.applied(to: ReaderSettings()).themeId, "softDark")
        let narrow = Preset.narrow.applied(to: ReaderSettings())
        XCTAssertEqual(narrow.themeId, "cream")
        XCTAssertEqual(narrow.cpl, 30)
        XCTAssertEqual(narrow.fontId, "lexend")
        // Every preset names a theme that exists, so applying it never silently falls back.
        for p in Preset.all {
            let s = p.applied(to: ReaderSettings())
            XCTAssertTrue(Theme.all.map(\.id).contains(s.themeId), p.id)
        }
        // Applying a preset over an oat page switches the page too (the preset owns the whole look).
        var oat = ReaderSettings()
        oat.themeId = "oat"
        XCTAssertEqual(Preset.balanced.applied(to: oat).themeId, "creamWhite")
    }

    func testPresetValuesAndKeptFields() {
        var base = ReaderSettings()
        base.voiceId = "keep.me"; base.ttsRate = 1.3; base.onboarded = true; base.marginGuide = true; base.grain = true
        let light = Preset.light.applied(to: base)
        XCTAssertEqual(light.themeId, "softDark")
        XCTAssertEqual(light.ruler, .lightbox)
        XCTAssertEqual(light.cpl, 40)
        XCTAssertEqual(light.voiceId, "keep.me")
        XCTAssertEqual(light.ttsRate, 1.3, accuracy: 1e-12)
        XCTAssertTrue(light.onboarded)
        XCTAssertTrue(light.marginGuide)
        XCTAssertFalse(light.grain)
        let narrow = Preset.narrow.applied(to: base)
        XCTAssertEqual(narrow.fontId, "lexend")
        XCTAssertEqual(narrow.cpl, 30)
        XCTAssertEqual(narrow.themeId, "cream")
        let balanced = Preset.balanced.applied(to: light)
        XCTAssertEqual(balanced.themeId, "creamWhite")
        XCTAssertEqual(balanced.ruler, .grey)
        XCTAssertEqual(balanced.cpl, 45)
    }

    // MARK: RulerMode and fonts

    func testRulerModes() throws {
        XCTAssertEqual(RulerMode.allCases, [.off, .grey, .shade, .underline, .lightbox])
        XCTAssertEqual(Set(RulerMode.allCases.map(\.label)).count, 5)
        for m in RulerMode.allCases {
            XCTAssertFalse(m.label.isEmpty)
            XCTAssertFalse(m.blurb.isEmpty)
            XCTAssertEqual(m.id, m.rawValue)
            XCTAssertNotEqual(m.label, m.label.uppercased())
        }
        let data = try JSONEncoder().encode([RulerMode.lightbox])
        XCTAssertEqual(String(data: data, encoding: .utf8), #"["lightbox"]"#)
    }

    func testFontsAndFallback() {
        XCTAssertEqual(ReaderFont.all.map(\.id), [
            "atkinson", "inclusivesans", "luciole", "system", "lexend", "verdana", "literata", "newyork", "georgia", "aleo",
            "opendyslexic", "rounded", "comicrelief", "courierprime",
        ])
        // The ids of 1.0 and 1.1 are in people's settings. They must never go away.
        for id in ["atkinson", "lexend", "literata", "system"] { XCTAssertEqual(ReaderFont.byId(id).id, id) }
        XCTAssertEqual(ReaderFont.byId("lexend").regular, "Lexend-Regular")
        XCTAssertEqual(ReaderFont.byId("lexend").bold, "Lexend-Bold")
        XCTAssertEqual(ReaderFont.byId("atkinson").regular, "AtkinsonHyperlegible-Regular")
        XCTAssertEqual(ReaderFont.byId("atkinson").bold, "AtkinsonHyperlegible-Bold")
        XCTAssertEqual(ReaderFont.byId("literata").regular, "Literata-Regular")
        XCTAssertEqual(ReaderFont.byId("literata").bold, "Literata-Bold")
        XCTAssertNil(ReaderFont.byId("system").regular)
        XCTAssertNil(ReaderFont.byId("system").bold)
        XCTAssertEqual(ReaderFont.byId("comic-sans").id, "atkinson")
        XCTAssertEqual(Set(ReaderFont.all.map(\.id)).count, ReaderFont.all.count)
    }

    func testBrand() {
        XCTAssertEqual(Brand.appName, "Lagom")
    }

    // MARK: Listening comfort settings (round 3)

    func testNewFieldsDefaultToOff() {
        let s = ReaderSettings()
        XCTAssertEqual(s.tiredNudgeMinutes, 0)
        XCTAssertEqual(s.sleepTimerMinutes, 0)
        XCTAssertEqual(ReaderSettings.allowedTiredNudgeMinutes, [0, 10, 15, 20, 30, 45])
        XCTAssertEqual(ReaderSettings.allowedSleepTimerMinutes, [0, 10, 15, 30, 45, 60])
    }

    func testAllowedValuesSurviveSanitize() {
        for m in ReaderSettings.allowedTiredNudgeMinutes {
            var s = ReaderSettings(); s.tiredNudgeMinutes = m; s.sanitize()
            XCTAssertEqual(s.tiredNudgeMinutes, m)
        }
        for m in ReaderSettings.allowedSleepTimerMinutes {
            var s = ReaderSettings(); s.sleepTimerMinutes = m; s.sanitize()
            XCTAssertEqual(s.sleepTimerMinutes, m)
        }
    }

    func testOddValuesSnapToTheNearestAllowedOne() {
        var s = ReaderSettings()
        s.tiredNudgeMinutes = 12; s.sleepTimerMinutes = 25
        s.sanitize()
        XCTAssertEqual(s.tiredNudgeMinutes, 10)     // 12 is nearer 10 than 15
        XCTAssertEqual(s.sleepTimerMinutes, 30)     // 25 is nearer 30 than 15
        s.tiredNudgeMinutes = 999; s.sleepTimerMinutes = 999
        s.sanitize()
        XCTAssertEqual(s.tiredNudgeMinutes, 45)
        XCTAssertEqual(s.sleepTimerMinutes, 60)
        s.tiredNudgeMinutes = -4; s.sleepTimerMinutes = Int.min
        s.sanitize()
        XCTAssertEqual(s.tiredNudgeMinutes, 0)
        XCTAssertEqual(s.sleepTimerMinutes, 0)
        s.tiredNudgeMinutes = Int.max; s.sleepTimerMinutes = 5
        s.sanitize()
        XCTAssertEqual(s.tiredNudgeMinutes, 45)
        XCTAssertEqual(s.sleepTimerMinutes, 0)      // 5 is nearer 0 than 10 (tie goes to the smaller)
    }

    func testOldSavedSettingsWithoutTheNewKeysStillLoad() throws {
        let s = try JSONDecoder().decode(ReaderSettings.self, from: Data(#"{"themeId":"softDark","sizePt":24}"#.utf8))
        XCTAssertEqual(s.tiredNudgeMinutes, 0)
        XCTAssertEqual(s.sleepTimerMinutes, 0)
        XCTAssertEqual(s.sizePt, 24)
    }

    func testNewFieldsRoundTripAndTolerateDamage() throws {
        var s = ReaderSettings(); s.tiredNudgeMinutes = 20; s.sleepTimerMinutes = 45
        let back = try JSONDecoder().decode(ReaderSettings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back, s)
        let bad = try JSONDecoder().decode(ReaderSettings.self, from: Data(#"{"tiredNudgeMinutes":"soon","sleepTimerMinutes":17,"cpl":38}"#.utf8))
        XCTAssertEqual(bad.tiredNudgeMinutes, 0)
        XCTAssertEqual(bad.sleepTimerMinutes, 15)   // 17 snaps to 15
        XCTAssertEqual(bad.cpl, 38)
    }

    func testPresetsKeepTheListeningComfortChoices() {
        var s = ReaderSettings(); s.tiredNudgeMinutes = 30; s.sleepTimerMinutes = 15
        for p in Preset.all {
            let r = p.applied(to: s)
            XCTAssertEqual(r.tiredNudgeMinutes, 30, p.id)
            XCTAssertEqual(r.sleepTimerMinutes, 15, p.id)
        }
    }

    func testRound3PresetSizes() {
        // CONTRACT-R4: default 21, presets 20-22.
        XCTAssertEqual(ReaderSettings().sizePt, 21)
        XCTAssertEqual(Preset.balanced.applied(to: ReaderSettings()).sizePt, 21)
        XCTAssertEqual(Preset.light.applied(to: ReaderSettings()).sizePt, 22)
        XCTAssertEqual(Preset.narrow.applied(to: ReaderSettings()).sizePt, 20)
        for p in Preset.all { XCTAssertTrue((20...22).contains(p.applied(to: ReaderSettings()).sizePt), p.id) }
    }
}
