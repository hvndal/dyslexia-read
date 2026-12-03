import Foundation
import DRCore

// Pure logic behind the Settings screen. Foundation and DRCore only (no SwiftUI), so it can be built and
// exercised on Linux. Nothing here draws or says anything to the reader.

/// Plain value stepping that avoids floating point drift: 1.5 + 4 x 0.05 is not exactly 1.7.
enum SettingsStep {
    /// Moves `value` by `delta` steps of `1 / perUnit`, then clamps into `lower...upper`.
    static func moved(_ value: Double, by delta: Int, perUnit: Double, lower: Double, upper: Double) -> Double {
        let index = Int((value * perUnit).rounded()) + delta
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

/// Line length moves in fives so a few taps cover the whole 25...55 range. A value that is not a multiple
/// of five (an older setting, say) snaps to the next multiple in the direction of travel.
enum LineLengthStep {
    static let narrow = 30
    static let standard = 45
    static let step = 5

    static func up(_ cpl: Int) -> Int {
        min(Typo.cpl.upperBound, (cpl / step + 1) * step)
    }

    static func down(_ cpl: Int) -> Int {
        max(Typo.cpl.lowerBound, ((cpl - 1) / step) * step)
    }

    static func canGoUp(_ cpl: Int) -> Bool { cpl < Typo.cpl.upperBound }
    static func canGoDown(_ cpl: Int) -> Bool { cpl > Typo.cpl.lowerBound }
}

/// Ranges and step sizes for the other steppers, in one place so the screen and the tests agree.
enum SettingsRanges {
    /// Text size moves one point at a time.
    static let sizePt = Typo.sizePt

    /// Letter spacing moves one hundredth of an em at a time.
    static let letterPerUnit = 100.0
    /// Line height moves five hundredths at a time (1.50, 1.55 ... 1.70).
    static let lineHeightPerUnit = 20.0
    /// Focus dim and grain strength move one hundredth at a time for grain, five hundredths for dim.
    static let dimPerUnit = 20.0
    static let grainPerUnit = 100.0
    /// Speech speed moves one tenth at a time.
    static let ratePerUnit = 10.0

    /// The strongest focus dim allowed on `theme`, and the weakest we offer.
    static func dimRange(for theme: Theme) -> ClosedRange<Double> {
        let maxDim = theme.maxDimAlpha
        return min(ReaderSettings.lightboxDimMin, maxDim)...maxDim
    }
}

/// Which preset, if any, matches the current settings.
enum SettingsPresetMatch {
    /// A preset counts as chosen when applying it would change nothing. Grain is ignored because a preset
    /// always switches it off, and it is a separate experimental extra.
    static func isActive(_ preset: Preset, settings: ReaderSettings) -> Bool {
        var expected = preset.applied(to: settings)
        expected.grain = settings.grain
        return expected == settings
    }
}

/// How strong the evidence behind a feature is. Matches the S / A / B tiers in docs/RESEARCH.md,
/// described honestly: "strong" is not "proven for everyone".
enum EvidenceLevel: String, CaseIterable {
    case strong, moderate, experimental
}
