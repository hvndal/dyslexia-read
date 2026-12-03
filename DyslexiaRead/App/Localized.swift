import SwiftUI
import DRCore

// Explicit-key lookups for the labels DRCore provides (docs/CONTRACT-R2.md section 5).
//
// DRCore keeps English text only as a fallback. Views never show it. They call the helpers below, which
// look the text up in Localizable.xcstrings by an explicit key:
//
//   theme.<id>.name        theme.<id>.blurb          ids: cream oat softDark warmDark
//   preset.<id>.name       preset.<id>.blurb         ids: balanced light narrow
//   ruler.<rawValue>.label ruler.<rawValue>.blurb    raw values: off grey shade underline lightbox
//   calibration.caveat     calibration.englishNote
//
// Use the `LocalizedStringKey` form with SwiftUI text and accessibility modifiers:
//   Text(theme.localizedName)       .accessibilityLabel(preset.localizedName)
// Use the `...String` form only where a plain `String` is required. It falls back to DRCore's English
// when a key is missing from the catalog, so a gap shows readable English and never a raw key.

/// The language of the device, used to pick sample texts and calibration passages.
/// "pt-BR" and "pt-PT" both give "pt". Falls back to "en".
enum AppLanguage {
    static var code: String {
        Locale.current.language.languageCode?.identifier ?? "en"
    }
}

private func catalogString(_ key: String, fallback: String) -> String {
    NSLocalizedString(key, value: fallback, comment: "Label provided by DRCore")
}

extension Theme {
    var localizedName: LocalizedStringKey { LocalizedStringKey("theme.\(id).name") }
    var localizedBlurb: LocalizedStringKey { LocalizedStringKey("theme.\(id).blurb") }
    var localizedNameString: String { catalogString("theme.\(id).name", fallback: name) }
    var localizedBlurbString: String { catalogString("theme.\(id).blurb", fallback: blurb) }
}

extension Preset {
    var localizedName: LocalizedStringKey { LocalizedStringKey("preset.\(id).name") }
    var localizedBlurb: LocalizedStringKey { LocalizedStringKey("preset.\(id).blurb") }
    var localizedNameString: String { catalogString("preset.\(id).name", fallback: name) }
    var localizedBlurbString: String { catalogString("preset.\(id).blurb", fallback: blurb) }
}

extension RulerMode {
    var localizedLabel: LocalizedStringKey { LocalizedStringKey("ruler.\(rawValue).label") }
    var localizedBlurb: LocalizedStringKey { LocalizedStringKey("ruler.\(rawValue).blurb") }
    var localizedLabelString: String { catalogString("ruler.\(rawValue).label", fallback: label) }
    var localizedBlurbString: String { catalogString("ruler.\(rawValue).blurb", fallback: blurb) }
}

extension Calibration {
    /// "Each font was tested on a single passage ..." in the device language.
    static var localizedCaveat: LocalizedStringKey { LocalizedStringKey("calibration.caveat") }
    static var localizedCaveatString: String { catalogString("calibration.caveat", fallback: caveat) }

    /// "Passages are in English." Shown when the device language has no calibration passages.
    static var localizedEnglishNote: LocalizedStringKey { LocalizedStringKey("calibration.englishNote") }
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
