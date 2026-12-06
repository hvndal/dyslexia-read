import Foundation
import Observation
import DRCore

/// App-wide state: the saved reading settings and which screen is showing.
/// There is no navigation stack. `route` is the whole navigation state.
@MainActor
@Observable
final class AppModel {
    enum Route: Equatable {
        case onboarding
        case library
        case paste
        case reader(UUID)
        case settings
        case calibration
        /// The Lagom Plus screen (one-time unlock). Open it with `showPlus(_:)`, leave with `closePlus()`.
        case plus
    }

    /// Always clamped into range and saved after every change.
    var settings: ReaderSettings {
        didSet { settingsDidChange() }
    }

    /// The screen on show.
    var route: Route

    /// Where Settings or Calibration should return to. Set by `go(_:)` when either screen is opened
    /// from the reader. `nil` means return to the library.
    var returnRoute: Route?

    /// True when the next reader screen should start reading aloud as soon as it opens (the Paste screen's
    /// "Listen now"). Only `open(_:listening:)` can set it, and it does so right after the route changes. The reader
    /// reads it when it appears and sets it back to `false`, so it only ever applies once. Any other navigation
    /// through `go(_:)` clears it, so a flag the reader never used cannot start listening on a later document.
    var listenOnOpen = false

    /// Which Plus feature sent the person to the Plus screen, so it can say why in one line. `nil` when it was
    /// opened on purpose (from Settings or the library).
    private(set) var plusFeature: PlusFeature?

    /// Where "Not now" (and Done, once unlocked) on the Plus screen goes back to.
    private(set) var plusReturnRoute: Route?

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var isReplacingSettings = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        var loaded = ReaderSettings.load(defaults)
        // A fresh install starts on the relaxed spacing (docs/CONTRACT-R4.md section 1). Saved settings are never
        // touched: this only applies when nothing has been stored yet.
        if defaults.object(forKey: ReaderSettings.storageKey) == nil {
            loaded = Self.firstRunSpacing(loaded)
        }
        loaded.sanitize()
        self.settings = loaded
        self.route = loaded.onboarded ? .library : .onboarding
    }

    /// Open a document in the reader. With `listening: true` the reader starts reading aloud at once.
    /// Both changes happen in this one call, before SwiftUI draws again, so the reader sees the flag the moment it
    /// appears.
    func open(_ id: UUID, listening: Bool = false) {
        go(.reader(id))
        listenOnOpen = listening
    }

    /// Switch screens instantly.
    func go(_ next: Route) {
        // Navigating any way other than `open(_:listening:)` never starts listening. This also clears a flag the
        // reader did not use, so it cannot carry over to a later visit.
        listenOnOpen = false
        guard next != route else { return }
        if next == .plus {
            plusReturnRoute = route
        } else if route == .plus {
            plusFeature = nil
        }
        switch (route, next) {
        case (.reader, .settings), (.reader, .calibration):
            returnRoute = route
        case (.settings, .calibration), (.calibration, .settings),
             (.settings, .plus), (.calibration, .plus), (.plus, .settings), (.plus, .calibration):
            // Through the Plus screen and back keeps where Settings returns to.
            break
        default:
            returnRoute = nil
        }
        route = next
    }

    /// For the Done button on Settings and Calibration: back to the reader if the screen was opened from
    /// there, otherwise the library.
    func closeSubscreen() {
        go(returnRoute ?? .library)
    }

    /// Open the Plus screen. `feature` is what the person tapped (nil when they opened it on purpose).
    /// Instant, like every other screen change. From the Plus screen itself it only updates the reason.
    func showPlus(_ feature: PlusFeature? = nil) {
        if route == .plus {
            plusFeature = feature
            return
        }
        go(.plus)
        plusFeature = feature
    }

    /// "Not now" or "Done" on the Plus screen: back to where it was opened from (the library if unknown).
    func closePlus() {
        let back = plusReturnRoute ?? .library
        plusReturnRoute = nil
        go(back == .plus ? .library : back)
    }

    /// Apply a preset's look, keeping the rest of the settings.
    func apply(_ preset: Preset) {
        settings = preset.applied(to: settings)
    }

    /// First-run setup: a preset's look on top of the first-run spacing (relaxed), so choosing a starting point
    /// on the first screen never takes the relaxed spacing away. Settings can change the spacing later.
    func applyOnboardingPreset(_ preset: Preset) {
        settings = Self.onboardingSettings(preset, from: settings)
    }

    /// `preset` applied to `settings`, then the first-run spacing density. Used to show which preset is on.
    static func onboardingSettings(_ preset: Preset, from settings: ReaderSettings) -> ReaderSettings {
        firstRunSpacing(preset.applied(to: settings))
    }

    /// `settings` with the first-run spacing density (relaxed: letter 0.06 em, line 1.65, paragraph 1.2).
    static func firstRunSpacing(_ settings: ReaderSettings) -> ReaderSettings {
        settings.applying(SpacingDensity.firstRunDefault)
    }

    /// Mark first-run setup as done.
    func finishOnboarding() {
        settings.onboarded = true
    }

    // MARK: Settings persistence

    private func settingsDidChange() {
        guard !isReplacingSettings else { return }
        var clean = settings
        clean.sanitize()
        if clean != settings {
            isReplacingSettings = true
            settings = clean
            isReplacingSettings = false
        }
        settings.save(defaults)
    }
}
