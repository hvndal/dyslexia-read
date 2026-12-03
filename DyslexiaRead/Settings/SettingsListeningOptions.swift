import SwiftUI

// Choices for the two Listening timers. Plain data and labels, no state.
// 0 always means off. The values match ReaderSettings.tiredNudgeMinutes and ReaderSettings.sleepTimerMinutes
// in DRCore (core3 owns the limits; ReaderSettings.sanitize() snaps anything else back to a listed value).
// Written without a compiler on this machine: unverified until macOS CI.

enum SettingsListeningOptions {
    /// Tired-eyes reminder choices, in minutes.
    static let tiredNudge: [Int] = [0, 10, 15, 20, 30, 45]
    /// Sleep timer default choices, in minutes.
    static let sleepTimer: [Int] = [0, 10, 15, 30, 45, 60]

    /// "Off" or "20 minutes".
    static func label(_ minutes: Int) -> Text {
        if minutes <= 0 {
            return Text("Off")
        }
        return Text("\(minutes) minutes")
    }
}
