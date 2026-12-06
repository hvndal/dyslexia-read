import Foundation
import DRCore

// The one place Settings names the Round 4 ReaderSettings fields whose names the contract does not fix
// (docs/CONTRACT-R4.md sections 4 and 5). Every Settings view reads and writes these through the computed
// properties below, so if DRCore names a field differently, only this file changes.
//
// Fields the contract does name (paragraphSpacing, dimmer, ttsRate, highlightMode, SpacingDensity) are used directly.
// Foundation and DRCore only, so it builds on Linux.

extension ReaderSettings {
    /// "Where was I?" recap card after 15+ minutes away (on by default; "Setting to turn off").
    var settingsRecap: Bool {
        get { recapEnabled }
        set { recapEnabled = newValue }
    }

    /// Rest reminder at a page turn after 20 / 45 minutes (opt-in, default off).
    var settingsRestReminder: Bool {
        get { restReminder }
        set { restReminder = newValue }
    }

    /// Labs: One word at a time (default off).
    var settingsOneWord: Bool {
        get { labOneWord }
        set { labOneWord = newValue }
    }

    /// Labs: One word at a time pace, words a minute (180...280, default 220).
    var settingsOneWordWPM: Int {
        get { oneWordWPM }
        set { oneWordWPM = newValue }
    }

    /// Labs: Bold word starts (default off).
    var settingsBoldStarts: Bool {
        get { labBoldStarts }
        set { labBoldStarts = newValue }
    }

    /// Applies a spacing density's letter spacing, line height and paragraph spacing, and nothing else
    /// (DRCore's `apply(_:)`, which also sanitises).
    mutating func applySettingsDensity(_ density: SpacingDensity) {
        apply(density)
    }
}
