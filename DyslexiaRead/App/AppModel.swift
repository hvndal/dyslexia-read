import Foundation
import Observation
import DRCore

/// App-wide state: the saved reading settings, which screen is showing and where Back goes.
/// There is no navigation stack from the system: `route` and `history` are the whole navigation state, so nothing slides.
@MainActor
@Observable
final class AppModel {
    /// The three places of the bar at the bottom.
    enum Tab: String, CaseIterable {
        case library, study, settings

        var route: Route {
            switch self {
            case .library: return .library
            case .study: return .study
            case .settings: return .settings
            }
        }
    }

    enum Route: Equatable {
        case onboarding
        // The tabs
        case library, study, settings
        // Bringing texts in
        case addText, paste, gallery
        /// The page of a free book, by its catalogue id.
        case book(String)
        /// "Ready to read": what was left out of an imported file.
        case importReport(UUID)
        // Reading
        case reader(UUID)
        case findPlace(UUID)
        // Study
        case ownSession
        /// Which text to study with.
        case chooseText
        // Trying things out
        case calibration, tryHub
        case compare(CompareTopic)
        /// The Lagom Plus screen (one-time unlock). Open it with `showPlus(_:)`, leave with `closePlus()`.
        case plus
    }

    /// Always clamped into range and saved after every change.
    var settings: ReaderSettings {
        didSet { settingsDidChange() }
    }

    /// The screen on show.
    private(set) var route: Route

    /// The screens Back returns to, last one first in line. Empty on a tab.
    private(set) var history: [Route] = []

    /// The tab a person is in. Texts opened from Study go back to Study, everything else to the library.
    private(set) var tab: Tab = .library

    /// The page of Settings on show. It lives here, so coming back from another screen opens the same page.
    var settingsPage: SettingsPage = .menu
    /// The page Settings was opened at. Back leaves Settings from there.
    private(set) var settingsEntry: SettingsPage = .menu

    /// True when the next reader screen should start reading aloud as soon as it opens ("Listen"). Only
    /// `open(_:listening:)` sets it, right after the route changes. The reader reads it when it appears and sets it back,
    /// so it applies once. Any other navigation clears it.
    var listenOnOpen = false

    /// What is typed on the paste screen, kept while the app runs, so leaving the screen loses nothing.
    var pasteTitle = ""
    var pasteText = ""

    /// How fast this person reads, learned on this device, for "about 6 minutes left".
    var pace: ReadingPace {
        didSet { if pace != oldValue { pace.save(defaults) } }
    }

    /// "New in Lagom", shown once to people who used an earlier version.
    private(set) var showsWhatsNew: Bool

    // MARK: Plus

    /// Which Plus feature sent the person to the Plus screen, so it can say why in one line. `nil` when it was
    /// opened on purpose (from Settings or the library).
    private(set) var plusFeature: PlusFeature?
    /// True when Lagom Plus is unlocked. RootView keeps it up to date. There is nothing to offer then, so a tap does its work
    /// at once.
    @ObservationIgnored var isPlus = false
    /// The Plus feature being offered in a card over the current screen (nil = no card).
    private(set) var plusPrompt: PlusFeature?
    /// What the tap that raised the offer wanted to do. Runs once Plus is unlocked, on the card or on the full screen, so
    /// buying carries straight on.
    @ObservationIgnored private var plusAction: (() -> Void)?
    /// Tidies up after "Not now", for example forgets a file that was read and not added.
    @ObservationIgnored private var plusDeclined: (() -> Void)?

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var isReplacingSettings = false

    static let whatsNewKey = "lagom.whatsNew.v1.2"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // Saved settings are never touched. A fresh install, with nothing stored yet, starts on the first-run values.
        let isFresh = defaults.object(forKey: ReaderSettings.storageKey) == nil
        var loaded = isFresh ? Self.firstRunSettings : ReaderSettings.load(defaults)
        loaded.sanitize()
        self.settings = loaded
        self.route = loaded.onboarded ? .library : .onboarding
        self.pace = ReadingPace.load(defaults)
        if isFresh || !loaded.onboarded { defaults.set(true, forKey: Self.whatsNewKey) }
        self.showsWhatsNew = !defaults.bool(forKey: Self.whatsNewKey)
    }

    /// What a new install starts with: the relaxed spacing (docs/CONTRACT-R4.md section 1) and the new comforts.
    static var firstRunSettings: ReaderSettings {
        ReaderSettings.freshInstall.applying(SpacingDensity.firstRunDefault)
    }

    // MARK: Moving between screens

    /// The bar at the bottom belongs to the three tabs. It is not there in Settings opened from a page, or deeper in Settings.
    var showsTabBar: Bool {
        guard history.isEmpty else { return false }
        switch route {
        case .library, .study: return true
        case .settings: return settingsPage == .menu
        default: return false
        }
    }

    /// Open a tab. The way back is forgotten: a tab is a beginning.
    func openTab(_ next: Tab) {
        settle()
        history = []
        tab = next
        if next == .settings {
            settingsEntry = .menu
            settingsPage = .menu
        }
        route = next.route
    }

    /// Go one screen further. Back returns here. Going to a screen that is already on the way back returns to it instead, so
    /// the way back never goes in circles.
    func go(_ next: Route) {
        if next == .library { return openTab(.library) }
        settle()
        guard next != route else { return }
        if let index = history.lastIndex(of: next) {
            history.removeSubrange(index...)
        } else if route != .onboarding {
            history.append(route)
        }
        route = next
    }

    /// Back: the screen this one was opened from, or the tab.
    func back() {
        settle()
        route = history.popLast() ?? tab.route
    }

    /// Open a document in the reader. With `listening: true` the reader starts reading aloud at once. Both changes happen in
    /// this one call, before SwiftUI draws again. Back leads to the tab, not to the import or book screens in between.
    func open(_ id: UUID, listening: Bool = false) {
        settle()
        if let index = history.lastIndex(of: .reader(id)) {
            history.removeSubrange(index...)
        } else {
            history = [tab == .study ? .study : .library]
        }
        route = .reader(id)
        listenOnOpen = listening
    }

    /// Open Settings at a page, from anywhere. Back returns to where this was called.
    func openSettings(_ page: SettingsPage = .menu) {
        settingsEntry = page
        settingsPage = page
        go(.settings)
    }

    /// Back inside Settings: up one page, or out of Settings from the page it was opened at.
    func settingsBack() {
        if settingsPage == settingsEntry || settingsPage == .menu {
            back()
        } else {
            settingsPage = settingsPage.parent
        }
    }

    /// Going anywhere closes an open offer and forgets a wish to listen that nobody used.
    private func settle() {
        listenOnOpen = false
        if plusPrompt != nil { declinePlus() }
    }

    func dismissWhatsNew() {
        showsWhatsNew = false
        defaults.set(true, forKey: Self.whatsNewKey)
    }

    // MARK: Offering Plus

    /// Offer Plus. For a tapped feature this shows a card over the current screen, and `action` runs as soon as Plus is
    /// unlocked. With no feature (opened on purpose) it opens the full Plus screen.
    func showPlus(_ feature: PlusFeature? = nil, then action: (() -> Void)? = nil) {
        guard let feature else {
            go(.plus)
            plusFeature = nil
            return
        }
        if isPlus {
            action?()
            return
        }
        plusPrompt = feature
        plusAction = action
        plusDeclined = nil
    }

    /// The same offer for something that already waits, such as a file that was read: `declined` tidies it away.
    func offerPlus(_ feature: PlusFeature, then action: @escaping () -> Void, declined: @escaping () -> Void) {
        showPlus(feature, then: action)
        if !isPlus { plusDeclined = declined }
    }

    /// "Not now" on the card, or a tap outside it.
    func dismissPlusPrompt() {
        guard plusPrompt != nil else { return }
        declinePlus()
    }

    /// "What Plus includes" on the card: the full screen. It remembers why you came and what you wanted to do.
    func openPlusScreen() {
        plusFeature = plusPrompt
        plusPrompt = nil
        listenOnOpen = false
        if route != .plus {
            history.append(route)
            route = .plus
        }
    }

    /// Plus was bought or restored: do what the tap asked for, without a second tap.
    func plusUnlocked() {
        let action = plusAction
        plusPrompt = nil
        plusAction = nil
        plusDeclined = nil
        guard let action else { return }
        if route == .plus {
            plusFeature = nil
            route = history.popLast() ?? tab.route
        }
        action()
    }

    /// "Not now" or "Done" on the Plus screen.
    func closePlus() {
        declinePlus()
        plusFeature = nil
        back()
    }

    private func declinePlus() {
        let declined = plusDeclined
        plusPrompt = nil
        plusAction = nil
        plusDeclined = nil
        declined?()
    }

    // MARK: Settings

    /// Apply a preset's look, keeping the rest of the settings.
    func apply(_ preset: Preset) {
        settings = preset.applied(to: settings)
    }

    /// First-run setup is done: `answers` are the settings chosen on the way (nothing is stored before this).
    func finishOnboarding(with answers: ReaderSettings) {
        var done = answers
        done.onboarded = true
        settings = done
        history = []
        tab = .library
        route = .library
    }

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
