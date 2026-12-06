import XCTest
@testable import DRCore

/// How the Comfort filter sits inside `ReaderSettings` (CONTRACT-R3 section 2): the switch, `effective()`,
/// `effectiveTheme`, re-clamping when the theme changes, and saved files from before the filter existed.
final class ComfortSettingsTests: XCTestCase {
    /// Settings where every field has been moved off its default, so a change to any of them shows.
    private func customised(theme: String = "oat") -> ReaderSettings {
        var s = ReaderSettings()
        s.themeId = theme
        s.fontId = "lexend"; s.sizePt = 22; s.cpl = 38; s.letterEm = 0.09; s.lineHeight = 1.62
        s.ruler = .underline; s.lightboxDim = 0.22; s.marginGuide = true; s.grain = false; s.grainOpacity = 0.045
        s.ttsRate = 1.2; s.voiceId = "voice.id"; s.onboarded = true; s.glassChrome = false
        s.tiredNudgeMinutes = 20; s.sleepTimerMinutes = 30
        return s
    }

    private func freshDefaults() -> (UserDefaults, String) {
        let suite = "DRCoreTests.comfort.\(UUID().uuidString)"
        return (UserDefaults(suiteName: suite)!, suite)
    }

    // MARK: The switch

    func testTheFilterIsOffByDefaultAndTheBundleIsTheDefaultBundle() {
        let s = ReaderSettings()
        XCTAssertFalse(s.comfortOn)
        XCTAssertEqual(s.comfort, ComfortFilter())
    }

    func testWithTheFilterOffNothingChangesWhateverTheBundleHolds() {
        for t in Theme.all {
            for f in ComfortGrid.inRangeFilters() {
                var s = customised(theme: t.id)
                s.comfort = f
                XCTAssertFalse(s.comfortOn)
                XCTAssertEqual(s.effective(), s, "\(t.id) \(f.tint) \(f.tintStrength) \(f.dim)")
                XCTAssertEqual(s.effectiveTheme, Theme.byId(t.id), t.id)
            }
        }
        for p in Preset.all {
            let s = p.applied(to: customised())
            XCTAssertEqual(s.effective(), s, p.id)
            XCTAssertEqual(s.effectiveTheme, s.theme, p.id)
        }
    }

    func testTurningTheFilterOnAndOffRestoresTheExactOriginal() {
        for t in Theme.all {
            for f in [ComfortFilter(), ComfortGrid.filter(.amber, 0.35, 0.25), ComfortGrid.filter(.none, 0, 0)] {
                var s = customised(theme: t.id)
                s.comfort = f
                let original = s
                s.comfortOn = true
                _ = s.effective()
                _ = s.effectiveTheme
                XCTAssertNotEqual(s, original, "only the switch differs")
                XCTAssertEqual(s.comfort, original.comfort, "the saved bundle is untouched")
                var off = s
                off.comfortOn = false
                XCTAssertEqual(off, original, "\(t.id): off puts back exactly what was there")
                XCTAssertEqual(off.effective(), original, t.id)
                XCTAssertEqual(off.effectiveTheme, original.theme, t.id)
            }
        }
    }

    func testEffectiveNeverMutatesTheStoredSettings() {
        for t in Theme.all {
            var s = customised(theme: t.id)
            s.comfortOn = true
            s.comfort = ComfortGrid.filter(.rose, 0.3, 0.2)
            let before = s
            _ = s.effective()
            _ = s.effectiveTheme
            XCTAssertEqual(s, before, t.id)
            XCTAssertEqual(s.ruler, .underline, "the stored ruler is still the user's")
            XCTAssertEqual(s.lineHeight, 1.62, accuracy: 1e-12)
            XCTAssertFalse(s.grain)
            XCTAssertEqual(s.grainOpacity, 0.045, accuracy: 1e-12)
        }
    }

    func testTheBundleAndTheUsersOwnSettingsAreIndependent() {
        let own = customised()
        var s = own
        s.comfortOn = true
        s.comfort = ComfortGrid.filter(.amber, 0.3, 0.1)
        s.comfort.gentleFocus = false
        s.comfort.grain = true
        s.comfort.extraLineHeight = 0.1
        s.comfort.grainOpacity = 0.05
        // Everything outside the two comfort fields is exactly what the user set.
        var rest = s
        rest.comfortOn = own.comfortOn
        rest.comfort = own.comfort
        XCTAssertEqual(rest, own)
        XCTAssertEqual(s.ruler, .underline)
        XCTAssertEqual(s.lineHeight, 1.62, accuracy: 1e-12)
        XCTAssertEqual(s.lightboxDim, 0.22, accuracy: 1e-12)
        XCTAssertFalse(s.grain)
        XCTAssertEqual(s.grainOpacity, 0.045, accuracy: 1e-12)
    }

    // MARK: effective(): the four contracted changes

    func testEffectiveAppliesTheContractedChanges() {
        var s = customised()
        s.comfortOn = true
        let e = s.effective()
        XCTAssertEqual(e.ruler, .lightbox, "the gentle focus band")
        XCTAssertTrue(e.grain, "the filter's grain")
        XCTAssertEqual(e.grainOpacity, 0.03, accuracy: 1e-12, "the filter's grain strength")
        XCTAssertEqual(e.lineHeight, 1.62 + 0.05, accuracy: 1e-12, "line height plus the filter's extra")
        XCTAssertLessThanOrEqual(e.lightboxDim, s.effectiveTheme.maxDimAlpha, "dim re-clamped on the drawn page")
    }

    func testGentleFocusDecidesTheRuler() {
        for mode in RulerMode.allCases {
            var s = customised()
            s.ruler = mode
            s.comfortOn = true
            s.comfort.gentleFocus = true
            XCTAssertEqual(s.effective().ruler, .lightbox, "from \(mode)")
            s.comfort.gentleFocus = false
            XCTAssertEqual(s.effective().ruler, mode, "left alone: \(mode)")
        }
    }

    func testGrainFollowsTheFilterNotTheLabSetting() {
        for userGrain in [true, false] {
            for filterGrain in [true, false] {
                for opacity in [0.02, 0.035, 0.05] {
                    var s = customised()
                    s.grain = userGrain
                    s.grainOpacity = 0.045
                    s.comfortOn = true
                    s.comfort.grain = filterGrain
                    s.comfort.grainOpacity = opacity
                    let e = s.effective()
                    XCTAssertEqual(e.grain, filterGrain, "user \(userGrain) filter \(filterGrain)")
                    XCTAssertEqual(e.grainOpacity, opacity, accuracy: 1e-12)
                }
            }
        }
    }

    func testLineHeightGainsTheExtraAndNeverPassesTheTop() {
        var base = 1.5
        while base <= 1.8 + 1e-9 {
            for extra in [0.0, 0.05, 0.1, 0.15] {
                var s = customised()
                s.lineHeight = base
                s.comfortOn = true
                s.comfort.extraLineHeight = extra
                let e = s.effective()
                XCTAssertEqual(e.lineHeight, min(Typo.lineHeight.upperBound, base + extra), accuracy: 1e-12, "\(base) + \(extra)")
                XCTAssertTrue(Typo.lineHeight.contains(e.lineHeight), "\(base) + \(extra)")
                XCTAssertGreaterThanOrEqual(e.lineHeight, base - 1e-12, "the filter never tightens the lines")
            }
            base += 0.05
        }
        var tall = customised()
        tall.lineHeight = 1.8
        tall.comfortOn = true
        tall.comfort.extraLineHeight = 0.15
        XCTAssertEqual(tall.effective().lineHeight, 1.8, accuracy: 1e-12, "capped at the top of Typo.lineHeight")
    }

    func testEffectiveLeavesEveryOtherSettingAlone() {
        for t in Theme.all {
            var s = customised(theme: t.id)
            s.comfortOn = true
            let e = s.effective()
            XCTAssertEqual(e.themeId, s.themeId)
            XCTAssertEqual(e.fontId, s.fontId)
            XCTAssertEqual(e.sizePt, s.sizePt)
            XCTAssertEqual(e.cpl, s.cpl)
            XCTAssertEqual(e.letterEm, s.letterEm, accuracy: 1e-12)
            XCTAssertEqual(e.marginGuide, s.marginGuide)
            XCTAssertEqual(e.ttsRate, s.ttsRate, accuracy: 1e-12)
            XCTAssertEqual(e.voiceId, s.voiceId)
            XCTAssertEqual(e.onboarded, s.onboarded)
            XCTAssertEqual(e.glassChrome, s.glassChrome)
            XCTAssertEqual(e.tiredNudgeMinutes, s.tiredNudgeMinutes)
            XCTAssertEqual(e.sleepTimerMinutes, s.sleepTimerMinutes)
            XCTAssertEqual(e.comfortOn, true)
            XCTAssertEqual(e.theme, s.theme, "effective().theme still names the base page; paint from effectiveTheme")
        }
    }

    func testEffectiveIsIdempotentAndPaintsTheSamePage() {
        for t in Theme.all {
            for f in ComfortGrid.inRangeFilters() {
                var s = customised(theme: t.id)
                s.comfortOn = true
                s.comfort = f
                let e = s.effective()
                XCTAssertEqual(e.effective(), e, "\(t.id) \(f.tint) \(f.tintStrength) \(f.dim): a second pass changes nothing")
                XCTAssertEqual(e.effectiveTheme, s.effectiveTheme, "the same page is drawn from either")
            }
        }
    }

    // MARK: effectiveTheme

    func testEffectiveThemeIsTheThemeWithTheFilterApplied() {
        for t in Theme.all {
            var s = ReaderSettings()
            s.themeId = t.id
            XCTAssertEqual(s.effectiveTheme, t)
            s.comfortOn = true
            XCTAssertEqual(s.effectiveTheme, t.applying(s.comfort), t.id)
            XCTAssertNotEqual(s.effectiveTheme.bg, t.bg, "\(t.id): the default filter shows")
            s.comfortOn = false
            XCTAssertEqual(s.effectiveTheme, t)
        }
    }

    func testEffectiveThemeMeetsThePageRulesAcrossTheGrid() {
        for t in Theme.all {
            for f in ComfortGrid.everyFilter() {
                var s = ReaderSettings()
                s.themeId = t.id
                s.comfortOn = true
                s.comfort = f        // assignments re-clamp; nothing here calls sanitize()
                PageRules.assertFine(s.effectiveTheme, base: t, "\(t.id) \(f.tint) \(f.tintStrength) \(f.dim)")
            }
        }
    }

    func testEffectiveThemeKeepsTheBaseIdentity() {
        var s = ReaderSettings()
        s.comfortOn = true
        for t in Theme.all {
            s.themeId = t.id
            XCTAssertEqual(s.effectiveTheme.id, t.id)
            XCTAssertEqual(s.effectiveTheme.name, t.name)
            XCTAssertEqual(s.effectiveTheme.dark, t.dark)
        }
    }

    // MARK: The focus band on the tinted page

    func testLightboxDimIsReclampedAgainstThePageThatIsActuallyDrawn() {
        var reduced = 0, untouched = 0
        for t in Theme.all {
            for f in [ComfortFilter(), ComfortGrid.filter(.rose, 0.35, 0.25), ComfortGrid.filter(.amber, 0.3, 0.15),
                      ComfortGrid.filter(.none, 0, 0.25), ComfortGrid.filter(.amber, 0.35, 0)] {
                for startDim in [0.10, 0.2, 0.3, 0.35, 0.45, 0.9] {
                    var s = ReaderSettings()
                    s.themeId = t.id
                    s.lightboxDim = startDim            // capped by the plain page at assignment
                    s.comfortOn = true
                    s.comfort = f
                    let drawn = s.effectiveTheme
                    let e = s.effective()
                    let ctx = "\(t.id) \(f.tint) \(f.tintStrength) \(f.dim) from \(startDim)"
                    XCTAssertLessThanOrEqual(e.lightboxDim, drawn.maxDimAlpha + 1e-12, ctx)
                    XCTAssertGreaterThanOrEqual(e.lightboxDim, min(ReaderSettings.lightboxDimMin, drawn.maxDimAlpha) - 1e-12, ctx)
                    let dimmed = Contrast.mix(drawn.bg, drawn.text, alpha: e.lightboxDim)
                    XCTAssertGreaterThanOrEqual(Contrast.ratio(dimmed, drawn.bg), 4.5, "dimmed text on the drawn page: \(ctx)")
                    XCTAssertLessThanOrEqual(e.lightboxDim, s.lightboxDim + 1e-12, "the filter never raises the dim: \(ctx)")
                    if s.lightboxDim <= drawn.maxDimAlpha {
                        XCTAssertEqual(e.lightboxDim, s.lightboxDim, accuracy: 1e-12, "left alone when it already fits: \(ctx)")
                        untouched += 1
                    } else {
                        XCTAssertEqual(e.lightboxDim, drawn.maxDimAlpha, accuracy: 1e-12, "lands on the cap: \(ctx)")
                        reduced += 1
                    }
                }
            }
        }
        XCTAssertGreaterThan(reduced, 0, "some tinted pages really are lower than the plain one")
        XCTAssertGreaterThan(untouched, 0, "and a dim that fits is left exactly as the user set it")
    }

    func testGentleFocusOnADarkPage() {
        for id in ["softDark", "warmDark"] {
            var s = ReaderSettings()
            s.themeId = id
            s.comfortOn = true
            let e = s.effective()
            XCTAssertEqual(e.ruler, .lightbox)
            XCTAssertTrue(s.effectiveTheme.dark)
            XCTAssertLessThanOrEqual(e.lightboxDim, s.effectiveTheme.maxDimAlpha)
            XCTAssertGreaterThanOrEqual(e.lightboxDim, ReaderSettings.lightboxDimMin)
        }
    }

    // MARK: Re-clamping when the theme or the bundle changes

    func testAssigningTheBundleReclampsItToThePage() {
        for t in Theme.all {
            var s = ReaderSettings()
            s.themeId = t.id
            s.comfort = ComfortGrid.filter(.rose, .nan, .infinity)
            XCTAssertEqual(s.comfort.tintStrength, 0.16, accuracy: 1e-12, "\(t.id) NaN -> default")
            XCTAssertEqual(s.comfort.dim, 0.06, accuracy: 1e-12, "\(t.id) infinity -> default")
            s.comfort = ComfortGrid.filter(.amber, 9, 9)
            XCTAssertTrue(ComfortFilter.tintStrengthRange.contains(s.comfort.tintStrength), t.id)
            XCTAssertTrue(ComfortFilter.dimRange.contains(s.comfort.dim), t.id)
            s.comfort.dim = 0.25              // changing one field of the stored bundle re-clamps as well
            var again = s.comfort
            again.sanitize(for: t)
            XCTAssertEqual(s.comfort, again, "\(t.id): the stored bundle is always inside what the page allows")
        }
    }

    func testSwitchingThemeReclampsTheBundleWithoutCallingSanitize() {
        var shrunk = 0
        for from in Theme.all {
            for to in Theme.all {
                var s = ReaderSettings()
                s.comfortOn = true
                s.themeId = from.id
                s.comfort = ComfortGrid.filter(.rose, 0.35, 0.25)
                let before = s.comfort
                s.themeId = to.id          // no sanitize()
                var settled = s.comfort
                settled.sanitize(for: to)
                XCTAssertEqual(s.comfort, settled, "\(from.id) -> \(to.id): already inside what \(to.id) allows")
                XCTAssertLessThanOrEqual(s.comfort.dim, before.dim + 1e-12, "\(from.id) -> \(to.id)")
                XCTAssertLessThanOrEqual(s.comfort.tintStrength, before.tintStrength + 1e-12, "\(from.id) -> \(to.id)")
                PageRules.assertFine(s.effectiveTheme, base: to, "\(from.id) -> \(to.id)")
                if s.comfort.dim < before.dim - 1e-12 { shrunk += 1 }
            }
        }
        XCTAssertGreaterThan(shrunk, 0, "moving to a page with less room must take the filter down")
    }

    func testMovingFromADarkPageToALightOneTakesTheDimDown() {
        // A dark page ignores the dim, so the bundle keeps 0.25 there. The light page cannot take it.
        var s = ReaderSettings()
        s.themeId = "softDark"
        s.comfort = ComfortGrid.filter(.rose, 0.35, 0.25)
        XCTAssertEqual(s.comfort.dim, 0.25, accuracy: 1e-12)
        s.themeId = "creamWhite"
        XCTAssertLessThan(s.comfort.dim, 0.25)
        XCTAssertGreaterThan(s.comfort.dim, 0.05)
        var settled = s.comfort
        settled.sanitize(for: .creamWhite)
        XCTAssertEqual(s.comfort, settled)
    }

    func testReassigningTheSameThemeKeepsTheBundle() {
        var s = ReaderSettings()
        s.comfort = ComfortGrid.filter(.amber, 0.2, 0.1)
        let before = s.comfort
        let sameId = s.themeId
        s.themeId = sameId
        XCTAssertEqual(s.comfort, before)
    }

    func testSanitizeIsIdempotentWithTheBundleInPlay() {
        for t in Theme.all {
            var s = ReaderSettings()
            s.themeId = t.id
            s.comfortOn = true
            s.comfort = ComfortGrid.filter(.rose, 0.35, 0.25)
            s.sanitize()
            let once = s
            s.sanitize()
            XCTAssertEqual(s, once, t.id)
        }
    }

    // MARK: Codable and saved files

    func testRoundTripKeepsTheSwitchAndTheBundle() throws {
        var s = customised()
        s.comfortOn = true
        s.comfort = ComfortGrid.filter(.amber, 0.22, 0.1)
        s.comfort.grain = false; s.comfort.gentleFocus = false; s.comfort.extraLineHeight = 0.1; s.comfort.grainOpacity = 0.04
        let back = try JSONDecoder().decode(ReaderSettings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back, s)
        XCTAssertTrue(back.comfortOn)
        XCTAssertEqual(back.comfort.tint, .amber)
    }

    func testTheSwitchAndTheBundleAreEncodedUnderTheirOwnKeys() throws {
        var s = ReaderSettings()
        s.comfortOn = true
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(s)) as? [String: Any]
        XCTAssertEqual(object?["comfortOn"] as? Bool, true)
        let comfort = object?["comfort"] as? [String: Any]
        XCTAssertEqual(comfort?["tint"] as? String, "rose")
        XCTAssertEqual(comfort?["gentleFocus"] as? Bool, true)
        XCTAssertNotNil(comfort?["tintStrength"])
    }

    func testSettingsSavedBeforeTheFilterExistedStillLoad() throws {
        // A file from the last release: no comfortOn, no comfort. Everything else must survive, the filter is off with
        // the default bundle, and the saved page is NOT migrated ("cream" stays soft cream).
        let json = #"{"themeId":"cream","fontId":"lexend","sizePt":24,"cpl":38,"letterEm":0.07,"lineHeight":1.55,"ruler":"underline","lightboxDim":0.3,"marginGuide":true,"grain":true,"grainOpacity":0.04,"ttsRate":1.2,"voiceId":"v.id","onboarded":true,"glassChrome":false,"tiredNudgeMinutes":20,"sleepTimerMinutes":30}"#
        let s = try JSONDecoder().decode(ReaderSettings.self, from: Data(json.utf8))
        XCTAssertFalse(s.comfortOn)
        XCTAssertEqual(s.comfort, ComfortFilter())
        XCTAssertEqual(s.themeId, "cream", "a saved page is never migrated to the new default")
        XCTAssertEqual(s.theme, Theme.cream)
        XCTAssertEqual(s.effectiveTheme, Theme.cream)
        XCTAssertEqual(s.fontId, "lexend")
        XCTAssertEqual(s.sizePt, 24)
        XCTAssertEqual(s.cpl, 38)
        XCTAssertEqual(s.letterEm, 0.07, accuracy: 1e-12)
        XCTAssertEqual(s.lineHeight, 1.55, accuracy: 1e-12)
        XCTAssertEqual(s.ruler, .underline)
        XCTAssertTrue(s.marginGuide)
        XCTAssertTrue(s.grain)
        XCTAssertEqual(s.voiceId, "v.id")
        XCTAssertTrue(s.onboarded)
        XCTAssertFalse(s.glassChrome)
        XCTAssertEqual(s.tiredNudgeMinutes, 20)
        XCTAssertEqual(s.sleepTimerMinutes, 30)
        XCTAssertEqual(s.effective(), s, "off means untouched")
    }

    func testAnOldFileLoadsThroughUserDefaultsToo() {
        let (defaults, suite) = freshDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(Data(#"{"themeId":"oat","sizePt":21,"onboarded":true}"#.utf8), forKey: ReaderSettings.storageKey)
        let s = ReaderSettings.load(defaults)
        XCTAssertEqual(s.themeId, "oat")
        XCTAssertEqual(s.sizePt, 21)
        XCTAssertFalse(s.comfortOn)
        XCTAssertEqual(s.comfort, ComfortFilter())
    }

    func testOldFilesWithoutAComfortKeyButWithTheSwitchStillGetTheDefaultBundle() throws {
        let s = try JSONDecoder().decode(ReaderSettings.self, from: Data(#"{"comfortOn":true,"themeId":"softDark"}"#.utf8))
        XCTAssertTrue(s.comfortOn)
        XCTAssertEqual(s.comfort, ComfortFilter())
        XCTAssertEqual(s.effectiveTheme, Theme.softDark.applying(ComfortFilter()))
    }

    func testDamagedFilterKeysFallBackWithoutLosingTheRest() throws {
        let cases = [#"{"comfort":7,"cpl":33}"#, #"{"comfort":"on","cpl":33}"#, #"{"comfort":null,"cpl":33}"#,
                     #"{"comfort":[1,2],"cpl":33}"#, #"{"comfortOn":"yes","cpl":33}"#, #"{"comfortOn":1,"cpl":33}"#]
        for json in cases {
            let s = try JSONDecoder().decode(ReaderSettings.self, from: Data(json.utf8))
            XCTAssertFalse(s.comfortOn, json)
            XCTAssertEqual(s.comfort, ComfortFilter(), json)
            XCTAssertEqual(s.cpl, 33, json)
        }
        let partly = try JSONDecoder().decode(ReaderSettings.self, from: Data(#"{"comfort":{"tint":"purple","dim":0.1,"grain":"yes"},"comfortOn":true}"#.utf8))
        XCTAssertTrue(partly.comfortOn)
        XCTAssertEqual(partly.comfort.tint, .rose)
        XCTAssertEqual(partly.comfort.dim, 0.1, accuracy: 1e-12)
        XCTAssertTrue(partly.comfort.grain)
    }

    func testDecodingLimitsTheSavedBundleByTheSavedPage() throws {
        for theme in Theme.all {
            let json = #"{"themeId":"\#(theme.id)","comfortOn":true,"comfort":{"tint":"rose","tintStrength":0.35,"dim":0.25}}"#
            let s = try JSONDecoder().decode(ReaderSettings.self, from: Data(json.utf8))
            var settled = s.comfort
            settled.sanitize(for: theme)
            XCTAssertEqual(s.comfort, settled, theme.id)
            PageRules.assertFine(s.effectiveTheme, base: theme, "decoded \(theme.id)")
            if !theme.dark { XCTAssertLessThan(s.comfort.dim, 0.25, theme.id) }
        }
    }

    func testDecodingOutOfRangeFilterNumbersClampsThem() throws {
        let json = #"{"themeId":"softDark","comfort":{"tintStrength":99,"dim":-5,"grainOpacity":1,"extraLineHeight":7}}"#
        let s = try JSONDecoder().decode(ReaderSettings.self, from: Data(json.utf8))
        XCTAssertEqual(s.comfort.tintStrength, 0.35, accuracy: 1e-12)
        XCTAssertEqual(s.comfort.dim, 0, accuracy: 1e-12)
        XCTAssertEqual(s.comfort.grainOpacity, 0.05, accuracy: 1e-12)
        XCTAssertEqual(s.comfort.extraLineHeight, 0.15, accuracy: 1e-12)
    }

    func testSaveThenLoadKeepsTheFilter() {
        let (defaults, suite) = freshDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        var s = customised()
        s.comfortOn = true
        s.comfort = ComfortGrid.filter(.amber, 0.2, 0.08)
        s.comfort.gentleFocus = false
        s.save(defaults)
        let back = ReaderSettings.load(defaults)
        XCTAssertEqual(back, s)
        XCTAssertTrue(back.comfortOn)
        XCTAssertFalse(back.comfort.gentleFocus)
    }

    // MARK: Presets and the filter

    func testPresetsKeepTheSwitchAndTheBundle() {
        for p in Preset.all {
            for on in [true, false] {
                var s = customised()
                s.comfortOn = on
                s.comfort = ComfortGrid.filter(.rose, 0.2, 0.08)   // fits every shipped page
                s.comfort.gentleFocus = false
                s.comfort.extraLineHeight = 0.1
                let r = p.applied(to: s)
                XCTAssertEqual(r.comfortOn, on, p.id)
                XCTAssertEqual(r.comfort, s.comfort, p.id)
            }
        }
    }

    func testApplyingAPresetReclampsTheBundleToItsPage() {
        var s = ReaderSettings()
        s.themeId = "softDark"
        s.comfortOn = true
        s.comfort = ComfortGrid.filter(.rose, 0.35, 0.25)
        let r = Preset.balanced.applied(to: s)      // dark page -> cream white page
        XCTAssertEqual(r.themeId, "creamWhite")
        var settled = r.comfort
        settled.sanitize(for: .creamWhite)
        XCTAssertEqual(r.comfort, settled)
        XCTAssertLessThan(r.comfort.dim, 0.25)
        PageRules.assertFine(r.effectiveTheme, base: .creamWhite, "after the preset")
    }
}
