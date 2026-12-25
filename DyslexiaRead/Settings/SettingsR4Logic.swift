import Foundation
import DRCore

// Pure logic for the Round 4 Settings controls (docs/CONTRACT-R4.md). Foundation and DRCore only, so it builds and
// is tested on Linux (applogic harness). Nothing here draws or says anything.
//
// Every range is DRCore's own where DRCore has one, so a control can never offer a value `ReaderSettings.sanitize()`
// would undo. The step sizes and the Plus threshold are the contract's.

/// Listening speed (R4 section 3): 0.7x to 2.0x in steps of 0.05. Speeds above 1.25x are part of Lagom Plus
/// (R4 section 6). Settings only marks them; it never blocks or clamps a speed because of Plus.
enum SettingsSpeed {
    /// Steps of five hundredths (`ReaderSettings.ttsRateStep`): 0.70, 0.75 ... 2.00.
    static var perUnit: Double { (1 / ReaderSettings.ttsRateStep).rounded() }
    /// The fastest speed that is free. Anything above is marked Plus.
    static let plusThreshold = Entitlement.freeMaxTTSRate

    static var range: ClosedRange<Double> { ReaderSettings.ttsRateRange }

    /// True when `rate` is above the free range.
    static func isPlus(_ rate: Double) -> Bool { rate > plusThreshold + 1e-9 }

    static func moved(_ rate: Double, by delta: Int) -> Double {
        SettingsStep.moved(rate, by: delta, perUnit: perUnit, lower: range.lowerBound, upper: range.upperBound)
    }
}

/// The on-screen dimmer (R4 section 2): a static scrim over the whole app, 0 to 60 percent in steps of 5.
enum SettingsDimmer {
    static let perUnit = 20.0

    static var range: ClosedRange<Double> { ReaderSettings.dimmerRange }

    static func moved(_ value: Double, by delta: Int) -> Double {
        SettingsStep.moved(value, by: delta, perUnit: perUnit, lower: range.lowerBound, upper: range.upperBound)
    }
}

/// Space between paragraphs, in line heights (R4 section 1): 0.5 to 2.0 in steps of 0.1.
enum SettingsParagraph {
    static let perUnit = 10.0

    static var range: ClosedRange<Double> { Typo.paragraphSpacing }

    static func moved(_ value: Double, by delta: Int) -> Double {
        SettingsStep.moved(value, by: delta, perUnit: perUnit, lower: range.lowerBound, upper: range.upperBound)
    }
}

/// Speed of "One word at a time" (R4 section 5), in words a minute: 180 to 280 in steps of 10, default 220.
enum SettingsOneWordSpeed {
    static var lower: Int { RSVPPlan.wpmRange.lowerBound }
    static var upper: Int { RSVPPlan.wpmRange.upperBound }
    static let step = 10
    static var standard: Int { RSVPPlan.defaultWPM }

    /// Moves `wpm` by `delta` steps. A value off the grid lands on the next grid value in the direction of travel;
    /// the result is always inside 180...280.
    static func moved(_ wpm: Int, by delta: Int) -> Int {
        let value = min(upper, max(lower, wpm))
        guard delta != 0 else { return value }
        let offset = value - lower
        let index: Int
        if offset % step == 0 {
            index = offset / step + delta
        } else if delta > 0 {
            index = offset / step + delta
        } else {
            index = offset / step + delta + 1
        }
        return min(upper, max(lower, lower + index * step))
    }

    static func canDecrease(_ wpm: Int) -> Bool { wpm > lower }
    static func canIncrease(_ wpm: Int) -> Bool { wpm < upper }
}

/// The Labs experiments (R4 section 5) are opt-in and switched off while the Comfort filter is on, so the two
/// never stack on one page.
enum SettingsLabs {
    static func available(comfortOn: Bool) -> Bool { !comfortOn }
}

/// Which spacing density, if any, matches the stored settings. DRCore's own `ReaderSettings.spacingDensity` decides,
/// and it reads the stored values (not `effective()`), so the Comfort filter's extra line spacing never hides the
/// chosen card.
enum SettingsDensityMatch {
    static func current(_ settings: ReaderSettings) -> SpacingDensity? {
        settings.spacingDensity
    }
}
