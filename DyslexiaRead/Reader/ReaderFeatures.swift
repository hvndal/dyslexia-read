// ReaderFeatures.swift
// The one place the reader reads the Round 4 settings fields and decides what Lagom Plus allows (CONTRACT-R4
// sections 1-6). Everything else in the reader works from a `ReaderFeatures` value, so a renamed DRCore field or a
// changed free/Plus split is a one-file fix.
//
// Lagom Plus (DRCore `Entitlement`; the unlock itself comes from the app's `PurchaseManager.isPlus`):
// - read-aloud speed: faster than 1.25x needs Plus. Without it the voice speaks at 1.25x at most; the stored setting
//   is never changed (`Entitlement.allowedTTSRate`).
// - lock-screen listening: without Plus no lock-screen or headset controls are installed, and listening pauses when
//   the app goes to the background.
// - sleep timer: without Plus there is none (the button is hidden and the Settings default is not used).
// - Personal Voice: a personal voice chosen earlier is not used without Plus (the best ordinary voice speaks instead).
// - Comfort filter: without Plus the reader's Comfort button opens the Plus screen. A filter that is already on can
//   always be switched off, and is still drawn (the reader never changes the stored setting by itself).
// - Labs (One word at a time, Bold word starts) and the rest reminder: Plus only. Labs are also off while the Comfort
//   filter is on (`ReaderSettings.effective()` already turns them off).
// Free: the reader, rulers, page colours, the dimmer, spacing, read aloud at 0.7x-1.25x with highlight, hear a word,
// Look up, "Where was I?". Reading text that is already in the library is never blocked.
//
// Foundation and DRCore only (the Personal Voice check is handed in), so it is tested on Linux.

import Foundation
import DRCore

struct ReaderFeatures: Equatable {
    var isPlus: Bool
    /// The speed the voice speaks at (the Settings speed, capped at 1.25x without Plus).
    var speechRate: Double
    /// The voice chosen in Settings, or nil when none is chosen or it is a personal voice without Plus.
    var voiceId: String?
    var sleepTimerAllowed: Bool
    /// Sleep timer default from Settings in minutes (0 without Plus).
    var sleepTimerMinutes: Int
    var tiredNudgeMinutes: Int
    var lockScreenAllowed: Bool
    var highlight: HighlightMode
    var recapEnabled: Bool
    var restReminder: Bool
    var oneWordAvailable: Bool
    var oneWordWPM: Int
    var boldStarts: Bool
    /// 0...0.6, the opacity of the on-screen dimmer. Free.
    var dimmer: Double
    var comfortAllowed: Bool

    /// - Parameters:
    ///   - settings: the stored settings (`AppModel.settings`), not `effective()`; the Comfort filter's effect on the
    ///     Labs switches is applied here.
    ///   - isPersonalVoice: true when a voice identifier is one of the person's own voices (VoiceCatalog on a device).
    init(settings: ReaderSettings, isPlus: Bool, isPersonalVoice: (String?) -> Bool = { _ in false }) {
        let drawn = settings.effective()
        self.isPlus = isPlus
        speechRate = Entitlement.allowedTTSRate(settings.ttsRate, isPlus: isPlus)
        let personalOK = Entitlement.isAllowed(.personalVoice, isPlus: isPlus)
        voiceId = (!personalOK && isPersonalVoice(settings.voiceId)) ? nil : settings.voiceId
        sleepTimerAllowed = Entitlement.isAllowed(.sleepTimer, isPlus: isPlus)
        sleepTimerMinutes = sleepTimerAllowed ? settings.sleepTimerMinutes : 0
        tiredNudgeMinutes = settings.tiredNudgeMinutes
        lockScreenAllowed = Entitlement.isAllowed(.lockScreenListening, isPlus: isPlus)
        highlight = settings.highlightMode
        recapEnabled = settings.recapEnabled && Entitlement.isAllowed(.recap, isPlus: isPlus)
        restReminder = settings.restReminder && Entitlement.isAllowed(.restReminder, isPlus: isPlus)
        let labs = Entitlement.isAllowed(.labs, isPlus: isPlus)
        oneWordAvailable = labs && drawn.labOneWord
        oneWordWPM = settings.oneWordWPM
        boldStarts = labs && drawn.labBoldStarts
        dimmer = min(max(settings.dimmer.isFinite ? settings.dimmer : 0, ReaderSettings.dimmerRange.lowerBound),
                     ReaderSettings.dimmerRange.upperBound)
        comfortAllowed = Entitlement.isAllowed(.comfortFilter, isPlus: isPlus)
    }

    /// The free app with default settings (before the view hands in the real ones).
    static let initial = ReaderFeatures(settings: ReaderSettings(), isPlus: false)

    /// What the Comfort button does: switch the filter (Plus, or switching an existing filter off) or ask for Plus.
    enum ComfortTap: Equatable { case toggle, askForPlus }

    static func comfortTap(comfortOn: Bool, allowed: Bool) -> ComfortTap {
        (allowed || comfortOn) ? .toggle : .askForPlus
    }
}
