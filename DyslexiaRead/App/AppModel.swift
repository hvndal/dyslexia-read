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

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var isReplacingSettings = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        var loaded = ReaderSettings.load(defaults)
        loaded.sanitize()
        self.settings = loaded
        self.route = loaded.onboarded ? .library : .onboarding
    }

    /// Switch screens instantly.
    func go(_ next: Route) {
        guard next != route else { return }
        switch (route, next) {
        case (.reader, .settings), (.reader, .calibration):
            returnRoute = route
        case (.settings, .calibration), (.calibration, .settings):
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

    /// Apply a preset's look, keeping the rest of the settings.
    func apply(_ preset: Preset) {
        settings = preset.applied(to: settings)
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
