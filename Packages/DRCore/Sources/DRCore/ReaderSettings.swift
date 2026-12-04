import Foundation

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
    /// 0.6...1.4, 1.0 is the normal voice speed.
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

    // MARK: Limits that are not part of `Typo`

    public static let lightboxDimMin: Double = 0.10
    public static let grainOpacityRange: ClosedRange<Double> = 0.02...0.05
    public static let ttsRateRange: ClosedRange<Double> = 0.6...1.4
    public static let allowedTiredNudgeMinutes: [Int] = [0, 10, 15, 20, 30, 45]
    public static let allowedSleepTimerMinutes: [Int] = [0, 10, 15, 30, 45, 60]
    public static let storageKey = "dyslexia-read.settings.v1"

    public init() {
        themeId = "creamWhite"
        fontId = "atkinson"
        sizePt = 18
        cpl = 45
        letterEm = 0.05
        lineHeight = 1.6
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
        grainOpacity = Self.clamp(grainOpacity, Self.grainOpacityRange, fallback: d.grainOpacity)
        ttsRate = Self.clamp(ttsRate, Self.ttsRateRange, fallback: d.ttsRate)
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
    }

    // MARK: Helpers

    /// Pristine defaults, built without running `sanitize()` (which itself needs them as fallbacks).
    private struct DefaultValues { let letterEm = 0.05, lineHeight = 1.6, grainOpacity = 0.03, ttsRate = 1.0, lightboxDim = 0.35 }
    private static let defaultValues = DefaultValues()

    /// Nearest allowed value (ties go to the smaller one). Anything below the list becomes the first entry (off).
    private static func snap(_ v: Int, to allowed: [Int]) -> Int {
        if allowed.contains(v) { return v }
        if v <= allowed[0] { return allowed[0] }
        return allowed.min { abs($0 - v) < abs($1 - v) || (abs($0 - v) == abs($1 - v) && $0 < $1) } ?? allowed[0]
    }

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
        var ruler: RulerMode
        var lightboxDim: Double
    }
    let values: Values

    /// Returns `s` with this preset's look applied. Voice, speech speed, margin guide, grain strength, the
    /// glass-bars choice, the break nudge, the sleep timer, the comfort filter (on or off, and its bundle) and the
    /// onboarded flag are kept. Grain is switched off because it is an experimental extra.
    public func applied(to s: ReaderSettings) -> ReaderSettings {
        var r = s
        r.themeId = values.themeId
        r.fontId = values.fontId
        r.sizePt = values.sizePt
        r.cpl = values.cpl
        r.letterEm = values.letterEm
        r.lineHeight = values.lineHeight
        r.ruler = values.ruler
        r.lightboxDim = values.lightboxDim
        r.grain = false
        r.sanitize()
        return r
    }

    public static let balanced = Preset(
        id: "balanced", name: "Balanced",
        blurb: "Cream page, 45 characters a line, gray reading bar.",
        values: Values(themeId: "creamWhite", fontId: "atkinson", sizePt: 18, cpl: 45, letterEm: 0.05,
                       lineHeight: 1.6, ruler: .grey, lightboxDim: 0.35))
    public static let light = Preset(
        id: "light", name: "Light-sensitive",
        blurb: "Soft dark page, gentle focus band, no motion.",
        values: Values(themeId: "softDark", fontId: "atkinson", sizePt: 18, cpl: 40, letterEm: 0.06,
                       lineHeight: 1.65, ruler: .lightbox, lightboxDim: 0.35))
    public static let narrow = Preset(
        id: "narrow", name: "Narrow focus",
        blurb: "Short lines for crowded text. About 30 characters.",
        values: Values(themeId: "cream", fontId: "lexend", sizePt: 20, cpl: 30, letterEm: 0.07,
                       lineHeight: 1.65, ruler: .grey, lightboxDim: 0.35))

    public static let all: [Preset] = [balanced, light, narrow]
}
