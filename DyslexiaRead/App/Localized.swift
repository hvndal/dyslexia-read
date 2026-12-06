import SwiftUI
import DRCore

// Explicit-key lookups for the labels DRCore provides (docs/CONTRACT-R2.md section 5).
//
// DRCore keeps English text only as a fallback. Views never show a raw key. They call the helpers below, which
// look the text up in Localizable.xcstrings by an explicit key:
//
//   theme.<id>.name        theme.<id>.blurb          ids: creamWhite cream oat softDark warmDark
//   preset.<id>.name       preset.<id>.blurb         ids: balanced light narrow
//   ruler.<rawValue>.label ruler.<rawValue>.blurb    raw values: off grey shade underline lightbox
//   calibration.caveat     calibration.englishNote
//
// Use the `LocalizedStringKey` form with SwiftUI text and accessibility modifiers:
//   Text(theme.localizedName)       .accessibilityLabel(preset.localizedName)
// Use the `...String` form only where a plain `String` is required. It falls back to DRCore's English
// when a key is missing from the catalog, so a gap shows readable English and never a raw key.
// The `LocalizedStringKey` form does the same: SwiftUI would print a missing explicit key as it is
// ("theme.creamWhite.name"), so each helper first asks the bundle whether the key exists and, if it does not,
// hands SwiftUI DRCore's English as the key instead (which the catalog then either translates or shows as written).

/// The language of the device, used to pick sample texts and calibration passages.
/// "pt-BR" and "pt-PT" both give "pt". Falls back to "en".
enum AppLanguage {
    static var code: String {
        Locale.current.language.languageCode?.identifier ?? "en"
    }
}

/// True when the string catalog in the bundle has this explicit key.
private func catalogHasKey(_ key: String) -> Bool {
    // `localizedString` returns `value` for a key it does not know. A value no catalog contains tells the cases apart.
    let missing = "\u{1}missing-key\u{1}"
    return Bundle.main.localizedString(forKey: key, value: missing, table: nil) != missing
}

private func catalogString(_ key: String, fallback: String) -> String {
    NSLocalizedString(key, value: fallback, comment: "Label provided by DRCore")
}

/// The explicit key when the catalog has it, otherwise DRCore's English (shown as written, or translated if the
/// catalog has that sentence as a key).
private func catalogKey(_ key: String, fallback: String) -> LocalizedStringKey {
    LocalizedStringKey(catalogHasKey(key) ? key : fallback)
}

extension Theme {
    var localizedName: LocalizedStringKey { catalogKey("theme.\(id).name", fallback: name) }
    var localizedBlurb: LocalizedStringKey { catalogKey("theme.\(id).blurb", fallback: blurb) }
    var localizedNameString: String { catalogString("theme.\(id).name", fallback: name) }
    var localizedBlurbString: String { catalogString("theme.\(id).blurb", fallback: blurb) }
}

extension Preset {
    var localizedName: LocalizedStringKey { catalogKey("preset.\(id).name", fallback: name) }
    var localizedBlurb: LocalizedStringKey { catalogKey("preset.\(id).blurb", fallback: blurb) }
    var localizedNameString: String { catalogString("preset.\(id).name", fallback: name) }
    var localizedBlurbString: String { catalogString("preset.\(id).blurb", fallback: blurb) }
}

extension RulerMode {
    var localizedLabel: LocalizedStringKey { catalogKey("ruler.\(rawValue).label", fallback: label) }
    var localizedBlurb: LocalizedStringKey { catalogKey("ruler.\(rawValue).blurb", fallback: blurb) }
    var localizedLabelString: String { catalogString("ruler.\(rawValue).label", fallback: label) }
    var localizedBlurbString: String { catalogString("ruler.\(rawValue).blurb", fallback: blurb) }
}

extension Calibration {
    /// "Each font was tested on a single passage ..." in the device language.
    static var localizedCaveat: LocalizedStringKey { catalogKey("calibration.caveat", fallback: caveat) }
    static var localizedCaveatString: String { catalogString("calibration.caveat", fallback: caveat) }

    /// "Passages are in English." Shown when the device language has no calibration passages.
    static var localizedEnglishNote: LocalizedStringKey {
        catalogKey("calibration.englishNote", fallback: "Passages are in English.")
    }
    static var localizedEnglishNoteString: String {
        catalogString("calibration.englishNote", fallback: "Passages are in English.")
    }
}

extension ReaderFont {
    /// Proper names ("Atkinson Hyperlegible", "Lexend", "Literata") are shown as they are.
    /// Only "Device default" is translated. Its key is the English text.
    var localizedName: LocalizedStringKey {
        id == "system" ? LocalizedStringKey("Device default") : LocalizedStringKey(name)
    }
}
