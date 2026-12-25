import Foundation
import DRCore

// Pure logic behind the Settings screen. Foundation and DRCore only (no SwiftUI), so it can be built and
// exercised on Linux. Nothing here draws or says anything to the reader.
//
// Round 3 (docs/CONTRACT-R3.md): the ranges widened (letter spacing 0.02...0.20 em, line height 1.5...1.8,
// 25...60 characters per line) and the comfort filter arrived. Every range is read from `Typo` so it cannot
// drift from DRCore; the comfort ranges mirror the contract and are only used to step a control. The real
// clamp is always `ComfortFilter.sanitize(for:)` and `ReaderSettings.sanitize()`, which AppModel runs after
// every change.

/// Plain value stepping that avoids floating point drift: 1.5 + 4 x 0.05 is not exactly 1.7.
enum SettingsStep {
    /// Moves `value` by `delta` steps of `1 / perUnit`, then clamps into `lower...upper`.
    ///
    /// A value that sits on the step grid moves exactly `delta` steps. A value that does not (an older saved
    /// setting, such as 0.05 on a grid of 0.02) first lands on the next grid value in the direction of travel,
    /// so one tap up from 0.05 gives 0.06 and one tap down gives 0.04, never a jump of three hundredths.
    /// `delta == 0` only clamps. A value that is not a number counts as `lower`.
    static func moved(_ value: Double, by delta: Int, perUnit: Double, lower: Double, upper: Double) -> Double {
        let safe = value.isFinite ? value : lower
        guard delta != 0, perUnit > 0 else { return min(upper, max(lower, safe)) }
        let scaled = safe * perUnit
        let nearest = scaled.rounded()
        let index: Int
        if abs(scaled - nearest) < 1e-6 {
            index = Int(nearest) + delta
        } else if delta > 0 {
            index = Int(scaled.rounded(.up)) + (delta - 1)
        } else {
            index = Int(scaled.rounded(.down)) + (delta + 1)
        }
        let next = Double(index) / perUnit
        return min(upper, max(lower, next))
    }

    /// True when `value` can still go down. A small tolerance absorbs binary rounding.
    static func canDecrease(_ value: Double, lower: Double) -> Bool { value > lower + 1e-9 }

    /// True when `value` can still go up.
    static func canIncrease(_ value: Double, upper: Double) -> Bool { value < upper - 1e-9 }

    /// Whole percent, for display: 0.05 -> 5.
    static func percent(_ value: Double) -> Int { Int((value * 100).rounded()) }
}

/// Line length moves in fives so a few taps cover the whole 25...60 range (25, 30 ... 60). A value that is
/// not a multiple of five (an older setting, say) snaps to the next multiple in the direction of travel, and
/// a value outside the range is pulled back into it.
enum LineLengthStep {
    static let narrow = 30
    static let standard = 45
    static let step = 5

    static func up(_ cpl: Int) -> Int {
        clamped((cpl / step + 1) * step)
    }

    static func down(_ cpl: Int) -> Int {
        clamped(((cpl - 1) / step) * step)
    }

    static func canGoUp(_ cpl: Int) -> Bool { cpl < Typo.cpl.upperBound }
    static func canGoDown(_ cpl: Int) -> Bool { cpl > Typo.cpl.lowerBound }

    /// Every value a person lands on when stepping from the bottom of the range to the top.
    static var stops: [Int] {
        var out = [Typo.cpl.lowerBound]
        var value = Typo.cpl.lowerBound
        while value < Typo.cpl.upperBound {
            let next = up(value)
            if next <= value { break }
            out.append(next)
            value = next
        }
        return out
    }

    private static func clamped(_ value: Int) -> Int {
        min(Typo.cpl.upperBound, max(Typo.cpl.lowerBound, value))
    }
}

/// Ranges and step sizes for the other steppers, in one place so the screen and the tests agree.
enum SettingsRanges {
    /// Text size moves one point at a time.
    static let sizePt = Typo.sizePt

    /// Letter spacing moves two hundredths of an em at a time (0.02, 0.04 ... 0.18): nine stops cover the range.
    static let letterPerUnit = 50.0
    /// Line height moves five hundredths at a time (1.50, 1.55 ... 1.80).
    static let lineHeightPerUnit = 20.0
    /// Focus dim moves five hundredths at a time; grain strength one hundredth.
    static let dimPerUnit = 20.0
    static let grainPerUnit = 100.0
    /// Speech speed moves five hundredths at a time (Round 4). The step and the Plus threshold live in `SettingsSpeed`
    /// (SettingsR4Logic.swift); this alias keeps one source.
    static var ratePerUnit: Double { SettingsSpeed.perUnit }

    /// The strongest focus dim allowed on `theme`, and the weakest we offer.
    static func dimRange(for theme: Theme) -> ClosedRange<Double> {
        let maxDim = theme.maxDimAlpha
        return min(ReaderSettings.lightboxDimMin, maxDim)...maxDim
    }
}

/// Ranges and step sizes for the comfort filter controls (docs/CONTRACT-R3.md section 2). The ranges are DRCore's
/// own (`ComfortFilter.*Range`); `ComfortFilter.sanitize(for:)` stays the real clamp, because the page must keep
/// its contrast and that depends on the theme and the tint.
enum ComfortRanges {
    /// How much of the tint shows. Steps of five hundredths: 0, 0.05 ... 0.35.
    static let tintStrength = ComfortFilter.tintStrengthRange
    static let tintStrengthPerUnit = 20.0
    /// Page dimming for light pages. Steps of five hundredths: 0 ... 0.25.
    static let dim = ComfortFilter.dimRange
    static let dimPerUnit = 20.0
    /// Fine grain strength, 2 to 5 percent in one hundredths.
    static let grainOpacity = ComfortFilter.grainOpacityRange
    static let grainPerUnit = 100.0
    /// Extra line height added while the filter is on. Steps of five hundredths: 0 ... 0.15.
    static let extraLineHeight = ComfortFilter.extraLineHeightRange
    static let extraLinePerUnit = 20.0

    /// Dimming only applies to light pages. A dark page ignores it, so the control is not offered there.
    static func offersDim(on theme: Theme) -> Bool { !theme.dark }

    /// The dim range the control can really reach: the strongest dim this page allows with the current tint
    /// (`ComfortFilter.maxDim(for:)`) caps the top, so a tap never asks for something the contrast rule would undo.
    static func dimRange(for filter: ComfortFilter, theme: Theme) -> ClosedRange<Double> {
        let top = min(dim.upperBound, filter.maxDim(for: theme))
        return dim.lowerBound...max(dim.lowerBound, top)
    }
}

/// Which preset, if any, matches the current settings.
enum SettingsPresetMatch {
    /// A preset counts as chosen when applying it would change nothing. Grain is ignored because a preset
    /// always switches it off, and it is a separate extra.
    static func isActive(_ preset: Preset, settings: ReaderSettings) -> Bool {
        var expected = preset.applied(to: settings)
        expected.grain = settings.grain
        // The glass bars and Pages or Scroll are not part of what a start point is.
        expected.glassChrome = settings.glassChrome
        expected.layout = settings.layout
        return expected == settings
    }
}

/// How strong the evidence behind a feature is. Matches the S / A / B tiers in docs/RESEARCH.md,
/// described honestly: "strong" is not "proven for everyone".
enum EvidenceLevel: String, CaseIterable {
    case strong, moderate, experimental
}

/// The two sample texts the Settings preview can show. The plain one is English; the accent one is French,
/// so the preview can show how accents sit with the extra room the reader gives them. They are content,
/// shown as they are, and the language tells the typesetter which line-height floor applies.
enum SettingsPreviewSample: Equatable, CaseIterable {
    case plain
    case accents

    /// One complete sentence from Alice's Adventures in Wonderland (public domain).
    static let plainText =
        "There was nothing so very remarkable in that; nor did Alice think it so very much out of the way to hear the Rabbit say to itself, \u{2018}Oh dear! Oh dear! I shall be late!\u{2019}"

    /// An original French sentence with accents, an elision, a ligature and French punctuation spacing
    /// (a no-break space before the exclamation mark and inside the guillemets).
    static let accentText =
        "L\u{2019}\u{00E9}t\u{00E9} dernier, pr\u{00E8}s de l\u{2019}\u{00E9}cole, nous avons trouv\u{00E9} un caf\u{00E9} tr\u{00E8}s calme o\u{00F9} l\u{2019}on sert des cr\u{00EA}pes, des \u{0153}ufs et du th\u{00E9}. \u{00AB}\u{00A0}C\u{2019}est ici\u{00A0}!\u{00A0}\u{00BB} dit Zo\u{00E9}, ravie."

    var text: String {
        switch self {
        case .plain: return SettingsPreviewSample.plainText
        case .accents: return SettingsPreviewSample.accentText
        }
    }

    /// BCP 47 language code of `text`.
    var language: String {
        switch self {
        case .plain: return "en"
        case .accents: return "fr"
        }
    }
}

/// What the app can say about Personal Voice, kept apart from AVFoundation so the wording logic is testable.
enum PersonalVoiceAccess: Equatable {
    case notDetermined
    case denied
    case unsupported
    case authorized
}

/// The state line under "Use my own voice (Personal Voice)".
enum PersonalVoiceStatus: Equatable {
    /// This device or system cannot use Personal Voice.
    case unsupported
    /// Not asked yet. The row asks when it is tapped.
    case notAsked
    /// Access was refused. It can only be changed in iOS Settings.
    case denied
    /// Allowed, but no personal voice has been recorded yet.
    case noneRecorded
    /// Allowed, with this many personal voices ready.
    case ready(count: Int)

    static func from(access: PersonalVoiceAccess, voiceCount: Int) -> PersonalVoiceStatus {
        switch access {
        case .unsupported: return .unsupported
        case .notDetermined: return .notAsked
        case .denied: return .denied
        case .authorized: return voiceCount > 0 ? .ready(count: voiceCount) : .noneRecorded
        }
    }

    /// True when tapping the row should show the system permission question.
    var canAsk: Bool { self == .notAsked }

    /// True when there is a personal voice to choose.
    var canChoose: Bool {
        if case .ready = self { return true }
        return false
    }
}
