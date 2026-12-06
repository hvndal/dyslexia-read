import Foundation
import DRCore

// Pure logic that needs the Round 3 DRCore additions (ComfortFilter, ReaderSettings.effective(),
// AccentSupport; docs/CONTRACT-R3.md sections 2 and 3). Foundation and DRCore only, so it builds on Linux.

/// How much room between lines the page really uses, and why it may differ from the setting.
enum SettingsAccent {
    /// The least line height a language needs so stacked accents never touch the line above
    /// (`AccentSupport.minLineHeight(forLanguage:)`: 1.5 plain, 1.55 for French and friends, up to 1.65).
    static func minimum(forLanguage language: String) -> Double {
        AccentSupport.minLineHeight(forLanguage: language)
    }

    /// The line height a page of `language` text is set with. Starts from what the reader draws for these
    /// settings (`effective()`: the user's line height, plus the comfort filter's extra while it is on),
    /// raises it to the language's minimum, and never goes above the top of `Typo.lineHeight`.
    static func lineHeight(settings: ReaderSettings, language: String) -> Double {
        let drawn = settings.effective().lineHeight
        return min(Typo.lineHeight.upperBound, max(drawn, minimum(forLanguage: language)))
    }

    /// True when the page uses more than the stored line height, because of the comfort filter or the language.
    static func differsFromSetting(settings: ReaderSettings, language: String) -> Bool {
        lineHeight(settings: settings, language: language) > settings.lineHeight + 1e-9
    }

    /// Why a page may use more than the stored line height. Drives the notes under "On the page".
    struct Reasons: Equatable {
        /// The comfort filter is on and adds its extra line spacing.
        var comfort: Bool
        /// The language's accent floor lifts the line height further (after the comfort filter's share).
        var accents: Bool

        var any: Bool { comfort || accents }
    }

    static func reasons(settings: ReaderSettings, language: String) -> Reasons {
        let drawn = settings.effective().lineHeight
        return Reasons(
            comfort: drawn > settings.lineHeight + 1e-9,
            accents: lineHeight(settings: settings, language: language) > drawn + 1e-9
        )
    }
}
