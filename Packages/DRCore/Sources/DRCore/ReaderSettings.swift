import Foundation

/// How the reader shows a text. Pages is the default and the only layout of version 1.1.
public enum ReadingLayout: String, Codable, CaseIterable, Identifiable, Sendable {
    case pages, scroll

    public var id: String { rawValue }
}

/// Everything the reader and settings screens persist. Always call `sanitize()` after editing.
public struct ReaderSettings: Codable, Equatable, Sendable {
    public var themeId: String {
        didSet { if themeId != oldValue { capDim(); capComfort() } }
    }
    public var fontId: String
    public var sizePt: Int
    /// Target characters per line.
    public var cpl: Int
    public var letterEm: Double
    public var lineHeight: Double
    /// Gap after each paragraph, in line heights (`Typo.paragraphSpacing`, 0.5...2.0).
    public var paragraphSpacing: Double
    public var ruler: RulerMode
    /// Lightbox / shade strength. Never above `theme.maxDimAlpha`, even right after the theme changes.
    public var lightboxDim: Double {
        didSet { capDim() }
    }
    public var marginGuide: Bool
    /// Static grain (lab feature). Never animated.
    public var grain: Bool
    /// 0.02...0.05
    public var grainOpacity: Double
    /// 0.7...2.0 in 0.05 steps, 1.0 is the normal voice speed. Speeds above 1.25 are Lagom Plus
    /// (`Entitlement.freeMaxTTSRate`); the stored value is not limited here, the app checks the entitlement.
    public var ttsRate: Double
    /// `AVSpeechSynthesisVoice.identifier`, nil = system default.
    public var voiceId: String?
    public var onboarded: Bool
    /// Liquid Glass on the reader and settings bars (iOS 26 only; older systems always draw the solid bar).
    /// A static material, never animated. Default on. Pure on/off: `sanitize()` has nothing to clamp.
    public var glassChrome: Bool
    /// Gentle "time for a break" nudge after this many minutes of reading. 0 = off. See `allowedTiredNudgeMinutes`.
    public var tiredNudgeMinutes: Int
    /// Stops listening after this many minutes. 0 = off. See `allowedSleepTimerMinutes`.
    public var sleepTimerMinutes: Int
    /// The one-tap "Comfort filter" switch (CONTRACT-R3 section 2). Off by default. Turning it on or off changes
    /// nothing else in the stored settings: the reader draws `effective()` and `effectiveTheme`.
    public var comfortOn: Bool
    /// The saved bundle the switch applies. Always kept inside what the current theme allows (see
    /// `ComfortFilter.sanitize(for:)`), including right after the theme changes.
    public var comfort: ComfortFilter {
        didSet { capComfort() }
    }
    /// On-screen dimmer, 0...0.6 (CONTRACT-R4 section 2): opacity of one static dark scrim over the whole app, so the
    /// hardware brightness can stay higher. 0 = off (default). Never animated.
    public var dimmer: Double
    /// What the read-aloud highlight shows. Default `.sentenceAndWord`.
    public var highlightMode: HighlightMode
    /// "Where was I?" card after 15+ minutes away (`ResumeRecap`). Default on.
    public var recapEnabled: Bool
    /// Rest reminder at a page turn after 20 / 45 minutes (`RestReminder`). Opt-in: default off.
    public var restReminder: Bool
    /// Labs: one word at a time (`RSVPPlan`). Default off. Drawn off while the comfort filter is on.
    public var labOneWord: Bool
    /// Labs: words per minute for one word at a time, 180...280 (`RSVPPlan.wpmRange`), default 220.
    public var oneWordWPM: Int
    /// Labs: bold word starts (`BoldStart`). Default off. Drawn off while the comfort filter is on.
    public var labBoldStarts: Bool
    /// The reading look to go back to while "Plain reader" is on; nil when it is off. See `settingPlain(_:)`.
    public var plainBackup: ReadingLook?

    // New in 1.2 (CONTRACT-R5 section 2.4). The value set by `init()` is what a person who updates gets, so it is what
    // 1.1 did; `freshInstall` holds the few that differ for new people.

    /// Pages or Scroll. Default `.pages`.
    public var layout: ReadingLayout
    /// Pictures in a text are drawn. Default on.
    public var showPictures: Bool
    /// Pictures are dimmed a little on dark pages. Default on.
    public var softPictures: Bool
    /// The description of a picture is read aloud. Default off.
    public var listenPictures: Bool
    /// "About 12 minutes left" in the reader. Off for people who update, on for a fresh install.
    public var showTimeLeft: Bool
    /// How strong the area colours are. Default `.full`.
    public var areaColors: AreaColorStrength
    /// The screen stays on while reading, for up to 10 minutes without a touch. Off for people who update, on for a
    /// fresh install.
    public var keepAwake: Bool

    /// What a new install starts from (the welcome may still change `layout` and the look).
    public static let freshInstall: ReaderSettings = {
        var s = ReaderSettings()
        s.showTimeLeft = true
        s.keepAwake = true
        return s
    }()

    // MARK: Limits that are not part of `Typo`

    public static let lightboxDimMin: Double = 0.10
    public static let grainOpacityRange: ClosedRange<Double> = 0.02...0.05
    public static let ttsRateRange: ClosedRange<Double> = 0.7...2.0
    /// Speed steps (CONTRACT-R4 section 3).
    public static let ttsRateStep: Double = 0.05
    public static let dimmerRange: ClosedRange<Double> = 0...0.6
    /// Paragraph gap used when older saved settings have none (CONTRACT-R4 "default 1.0"). A fresh install starts
    /// with the relaxed density instead (1.2).
    public static let legacyParagraphSpacing: Double = 1.0
    public static let allowedTiredNudgeMinutes: [Int] = [0, 10, 15, 20, 30, 45]
    public static let allowedSleepTimerMinutes: [Int] = [0, 10, 15, 30, 45, 60]
    public static let storageKey = "dyslexia-read.settings.v1"

    public init() {
        themeId = "creamWhite"
        fontId = "atkinson"
        sizePt = 21
        cpl = 45
        letterEm = SpacingDensity.firstRunDefault.letterEm
        lineHeight = SpacingDensity.firstRunDefault.lineHeight
        paragraphSpacing = SpacingDensity.firstRunDefault.paragraphSpacing
        ruler = .grey
        lightboxDim = 0.35
        marginGuide = false
        grain = false
        grainOpacity = 0.03
        ttsRate = 1.0
        voiceId = nil
        onboarded = false
        glassChrome = true
        tiredNudgeMinutes = 0
        sleepTimerMinutes = 0
        comfortOn = false
        comfort = ComfortFilter()
        dimmer = 0
        highlightMode = .sentenceAndWord
        recapEnabled = true
        restReminder = false
        labOneWord = false
        oneWordWPM = RSVPPlan.defaultWPM
        labBoldStarts = false
        plainBackup = nil
        layout = .pages
        showPictures = true
        softPictures = true
        listenPictures = false
        showTimeLeft = false
        areaColors = .full
        keepAwake = false
        sanitize()
    }

    public var theme: Theme { Theme.byId(themeId) }

    /// Clamps every field into its allowed range. Unknown theme or font ids fall back to the defaults.
    /// Idempotent.
    public mutating func sanitize() {
        let d = ReaderSettings.defaultValues
        themeId = Theme.byId(themeId).id
        fontId = ReaderFont.byId(fontId).id
        sizePt = min(max(sizePt, Typo.sizePt.lowerBound), Typo.sizePt.upperBound)
        cpl = min(max(cpl, Typo.cpl.lowerBound), Typo.cpl.upperBound)
        letterEm = Self.clamp(letterEm, Typo.letterEm, fallback: d.letterEm)
        lineHeight = Self.clamp(lineHeight, Typo.lineHeight, fallback: d.lineHeight)
        paragraphSpacing = Self.clamp(paragraphSpacing, Typo.paragraphSpacing, fallback: d.paragraphSpacing)
        grainOpacity = Self.clamp(grainOpacity, Self.grainOpacityRange, fallback: d.grainOpacity)
        ttsRate = Self.snapRate(Self.clamp(ttsRate, Self.ttsRateRange, fallback: d.ttsRate))
        dimmer = Self.clamp(dimmer, Self.dimmerRange, fallback: 0)
        oneWordWPM = min(max(oneWordWPM, RSVPPlan.wpmRange.lowerBound), RSVPPlan.wpmRange.upperBound)
        let maxDim = theme.maxDimAlpha
        lightboxDim = Self.clamp(lightboxDim, min(Self.lightboxDimMin, maxDim)...maxDim, fallback: min(d.lightboxDim, maxDim))
        tiredNudgeMinutes = Self.snap(tiredNudgeMinutes, to: Self.allowedTiredNudgeMinutes)
        sleepTimerMinutes = Self.snap(sleepTimerMinutes, to: Self.allowedSleepTimerMinutes)
        if let v = voiceId, v.isEmpty { voiceId = nil }
        capComfort()
    }

    // MARK: Persistence

    /// Reads saved settings. Missing, damaged or out-of-range data never throws: it falls back to defaults.
    public static func load(_ defaults: UserDefaults = .standard) -> ReaderSettings {
        guard let data = defaults.data(forKey: storageKey),
              var s = try? JSONDecoder().decode(ReaderSettings.self, from: data) else {
            return ReaderSettings()
        }
        s.sanitize()
        return s
    }

    public func save(_ defaults: UserDefaults = .standard) {
        var copy = self
        copy.sanitize()
        guard let data = try? JSONEncoder().encode(copy) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }

    // MARK: Codable (tolerant: a missing or damaged key keeps its default, so a future version never wipes settings)

    private enum CodingKeys: String, CodingKey {
        case themeId, fontId, sizePt, cpl, letterEm, lineHeight, ruler, lightboxDim, marginGuide
        case grain, grainOpacity, ttsRate, voiceId, onboarded, glassChrome, tiredNudgeMinutes, sleepTimerMinutes
        case comfortOn, comfort
        case paragraphSpacing, dimmer, highlightMode, recapEnabled, restReminder, labOneWord, oneWordWPM, labBoldStarts
        case plainBackup
        case layout, showPictures, softPictures, listenPictures, showTimeLeft, areaColors, keepAwake
    }

    public init(from decoder: Decoder) throws {
        self.init()
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else { return }
        func get<T: Decodable>(_ key: CodingKeys, _ current: T) -> T {
            ((try? c.decodeIfPresent(T.self, forKey: key)) ?? nil) ?? current
        }
        // Assign the theme before the dim so the dim cap uses the right theme.
        themeId = get(.themeId, themeId)
        fontId = get(.fontId, fontId)
        sizePt = get(.sizePt, sizePt)
        cpl = get(.cpl, cpl)
        letterEm = get(.letterEm, letterEm)
        lineHeight = get(.lineHeight, lineHeight)
        ruler = get(.ruler, ruler)
        lightboxDim = get(.lightboxDim, lightboxDim)
        marginGuide = get(.marginGuide, marginGuide)
        grain = get(.grain, grain)
        grainOpacity = get(.grainOpacity, grainOpacity)
        ttsRate = get(.ttsRate, ttsRate)
        voiceId = get(.voiceId, voiceId)
        onboarded = get(.onboarded, onboarded)
        glassChrome = get(.glassChrome, glassChrome)
        tiredNudgeMinutes = get(.tiredNudgeMinutes, tiredNudgeMinutes)
        sleepTimerMinutes = get(.sleepTimerMinutes, sleepTimerMinutes)
        comfortOn = get(.comfortOn, comfortOn)
        comfort = get(.comfort, comfort)      // after themeId, so the filter is limited by the saved theme
        // Settings saved before CONTRACT-R4 have no paragraph gap: they keep the reader's old look (1.0 line),
        // not the first-run relaxed density.
        paragraphSpacing = get(.paragraphSpacing, Self.legacyParagraphSpacing)
        dimmer = get(.dimmer, dimmer)
        highlightMode = get(.highlightMode, highlightMode)
        recapEnabled = get(.recapEnabled, recapEnabled)
        restReminder = get(.restReminder, restReminder)
        labOneWord = get(.labOneWord, labOneWord)
        oneWordWPM = get(.oneWordWPM, oneWordWPM)
        labBoldStarts = get(.labBoldStarts, labBoldStarts)
        plainBackup = get(.plainBackup, plainBackup)
        layout = get(.layout, layout)
        showPictures = get(.showPictures, showPictures)
        softPictures = get(.softPictures, softPictures)
        listenPictures = get(.listenPictures, listenPictures)
        showTimeLeft = get(.showTimeLeft, showTimeLeft)
        areaColors = get(.areaColors, areaColors)
        keepAwake = get(.keepAwake, keepAwake)
        sanitize()
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(themeId, forKey: .themeId)
        try c.encode(fontId, forKey: .fontId)
        try c.encode(sizePt, forKey: .sizePt)
        try c.encode(cpl, forKey: .cpl)
        try c.encode(letterEm, forKey: .letterEm)
        try c.encode(lineHeight, forKey: .lineHeight)
        try c.encode(ruler, forKey: .ruler)
        try c.encode(lightboxDim, forKey: .lightboxDim)
        try c.encode(marginGuide, forKey: .marginGuide)
        try c.encode(grain, forKey: .grain)
        try c.encode(grainOpacity, forKey: .grainOpacity)
        try c.encode(ttsRate, forKey: .ttsRate)
        try c.encodeIfPresent(voiceId, forKey: .voiceId)
        try c.encode(onboarded, forKey: .onboarded)
        try c.encode(glassChrome, forKey: .glassChrome)
        try c.encode(tiredNudgeMinutes, forKey: .tiredNudgeMinutes)
        try c.encode(sleepTimerMinutes, forKey: .sleepTimerMinutes)
        try c.encode(comfortOn, forKey: .comfortOn)
        try c.encode(comfort, forKey: .comfort)
        try c.encode(paragraphSpacing, forKey: .paragraphSpacing)
        try c.encode(dimmer, forKey: .dimmer)
        try c.encode(highlightMode, forKey: .highlightMode)
        try c.encode(recapEnabled, forKey: .recapEnabled)
        try c.encode(restReminder, forKey: .restReminder)
        try c.encode(labOneWord, forKey: .labOneWord)
        try c.encode(oneWordWPM, forKey: .oneWordWPM)
        try c.encode(labBoldStarts, forKey: .labBoldStarts)
        try c.encodeIfPresent(plainBackup, forKey: .plainBackup)
        try c.encode(layout, forKey: .layout)
        try c.encode(showPictures, forKey: .showPictures)
        try c.encode(softPictures, forKey: .softPictures)
        try c.encode(listenPictures, forKey: .listenPictures)
        try c.encode(showTimeLeft, forKey: .showTimeLeft)
        try c.encode(areaColors, forKey: .areaColors)
        try c.encode(keepAwake, forKey: .keepAwake)
    }

    // MARK: Helpers

    /// Pristine defaults, built without running `sanitize()` (which itself needs them as fallbacks).
    private struct DefaultValues {
        let letterEm = 0.06, lineHeight = 1.65, paragraphSpacing = 1.2, grainOpacity = 0.03, ttsRate = 1.0, lightboxDim = 0.35
    }
    private static let defaultValues = DefaultValues()

    /// Nearest allowed value (ties go to the smaller one). Anything below the list becomes the first entry (off).
    private static func snap(_ v: Int, to allowed: [Int]) -> Int {
        if allowed.contains(v) { return v }
        if v <= allowed[0] { return allowed[0] }
        return allowed.min { abs($0 - v) < abs($1 - v) || (abs($0 - v) == abs($1 - v) && $0 < $1) } ?? allowed[0]
    }

    /// Nearest 0.05 step. Divides by 20 so 1.05 comes back exactly as the literal 1.05.
    static func snapRate(_ v: Double) -> Double { (v * 20).rounded() / 20 }

    private mutating func capDim() {
        let maxDim = theme.maxDimAlpha
        if lightboxDim > maxDim { lightboxDim = maxDim }
    }

    /// Keeps the comfort filter inside what the current theme allows (assigns only when something changed).
    private mutating func capComfort() {
        var limited = comfort
        limited.sanitize(for: theme)
        if limited != comfort { comfort = limited }
    }

    private static func clamp(_ v: Double, _ r: ClosedRange<Double>, fallback: Double) -> Double {
        guard v.isFinite else { return fallback }
        return min(max(v, r.lowerBound), r.upperBound)
    }
}

/// One-tap starting points.
public struct Preset: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let blurb: String

    struct Values: Equatable, Sendable {
        var themeId: String
        var fontId: String
        var sizePt: Int
        var cpl: Int
        var letterEm: Double
        var lineHeight: Double
        var paragraphSpacing: Double
        var ruler: RulerMode
        var lightboxDim: Double
        /// nil: the preset leaves the person's choice alone. `SettingsPresetMatch` in the app ignores both, so adding
        /// them took nobody's "Selected" mark away.
        var glassChrome: Bool? = nil
        var layout: ReadingLayout? = nil
    }
    let values: Values

    /// Returns `s` with this preset's look applied (page, font, size, line length, letter, line and paragraph spacing,
    /// reading guide). Voice, speech speed, highlight mode, margin guide, grain strength, the glass-bars choice and the layout (except
    /// "Light-sensitive", which turns glass off and uses pages), the
    /// break nudge, the sleep timer, the dimmer, the comfort filter (on or off, and its bundle), the recap and rest
    /// reminder choices, the Labs switches and the onboarded flag are kept. Grain is switched off because it is an
    /// experimental extra.
    public func applied(to s: ReaderSettings) -> ReaderSettings {
        var r = s
        r.themeId = values.themeId
        r.fontId = values.fontId
        r.sizePt = values.sizePt
        r.cpl = values.cpl
        r.letterEm = values.letterEm
        r.lineHeight = values.lineHeight
        r.paragraphSpacing = values.paragraphSpacing
        r.ruler = values.ruler
        r.lightboxDim = values.lightboxDim
        r.grain = false
        if let glass = values.glassChrome { r.glassChrome = glass }
        if let layout = values.layout { r.layout = layout }
        r.sanitize()
        return r
    }

    public static let balanced = Preset(
        id: "balanced", name: "Balanced",
        blurb: "Cream page, 45 characters a line, gray reading bar.",
        values: Values(themeId: "creamWhite", fontId: "atkinson", sizePt: 21, cpl: 45, letterEm: 0.06,
                       lineHeight: 1.65, paragraphSpacing: 1.2, ruler: .grey, lightboxDim: 0.35))
    public static let light = Preset(
        id: "light", name: "Light-sensitive",
        blurb: "Soft dark page, gentle focus band, no motion.",
        values: Values(themeId: "softDark", fontId: "atkinson", sizePt: 22, cpl: 40, letterEm: 0.06,
                       lineHeight: 1.65, paragraphSpacing: 1.2, ruler: .lightbox, lightboxDim: 0.35,
                       glassChrome: false, layout: .pages))
    public static let narrow = Preset(
        id: "narrow", name: "Narrow focus",
        blurb: "Short lines for crowded text. About 30 characters.",
        values: Values(themeId: "cream", fontId: "lexend", sizePt: 20, cpl: 30, letterEm: 0.07,
                       lineHeight: 1.65, paragraphSpacing: 1.0, ruler: .grey, lightboxDim: 0.35))

    public static let all: [Preset] = [balanced, light, narrow]
}
