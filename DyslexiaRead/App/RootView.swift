import SwiftUI
import UIKit
import DRCore

/// The only router. It swaps whole screens instantly. There are no stacks, sheets or transitions.
@MainActor
struct RootView: View {
    let model: AppModel
    let library: LibraryModel
    var purchases: PurchaseManager = .shared

    @Environment(\.scenePhase) private var scenePhase

    /// The reader draws its own grain over the page. Every other screen gets grain from here so the
    /// Settings screen shows the real effect while it is being adjusted.
    /// Set to `false` if ReaderView does not draw `GrainOverlay`.
    static let readerDrawsOwnGrain = true

    private var isReader: Bool {
        if case .reader = model.route { return true }
        return false
    }

    var body: some View {
        // Everything is drawn from the settings as the reader should see them: with the Comfort filter on,
        // that is the tinted, dimmed theme and the filter's grain. The stored settings are never changed, so
        // switching the filter off brings back the exact page the person set up.
        let settings = model.settings.effective()
        let theme = model.settings.effectiveTheme
        ZStack {
            theme.bgColor.ignoresSafeArea()
            screen
            if settings.grain && !(isReader && Self.readerDrawsOwnGrain) {
                GrainOverlay(settings: settings)
            }
        }
        .environment(model)
        .environment(library)
        .environment(purchases)
        .environment(\.drTheme, theme)
        .environment(\.drGlassChrome, settings.glassChrome)
        .tint(theme.accentColor)
        .preferredColorScheme(theme.colorScheme)
        // Zero motion: no implicit or explicit animation passes through this view.
        .transaction {
            $0.animation = nil
            $0.disablesAnimations = true
        }
        // Keyed on the whole drawn theme, so a tint or dim change repaints the window too, not only a new theme id.
        .onChange(of: theme, initial: true) { _, newTheme in
            WindowChrome.apply(newTheme)
        }
        .onChange(of: purchases.isPlus, initial: true) { _, unlocked in
            library.isPlus = unlocked
        }
        .onChange(of: model.route) { _, _ in
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active {
                UIView.setAnimationsEnabled(false)
                // Shared texts past the free ones wait for Plus; the library needs to know before it imports them.
                library.isPlus = purchases.isPlus
                // Texts sent from other apps with Share > "Send to reader" land in the library.
                library.importSharedInbox()
            } else {
                library.flushPendingPosition()
            }
        }
    }

    @ViewBuilder
    private var screen: some View {
        switch model.route {
        case .onboarding:
            OnboardingView(model: model)
        case .library:
            LibraryView(model: model, library: library)
        case .paste:
            PasteView(model: model, library: library)
        case .reader(let id):
            ReaderView(documentID: id, model: model, library: library)
                .id(id)
        case .settings:
            SettingsView(model: model)
        case .calibration:
            CalibrationView(model: model)
        case .plus:
            PlusView(model: model, purchases: purchases)
        }
    }
}

/// Paints the window itself in the theme colour so no system white or black shows during
/// rotation or while the keyboard moves.
@MainActor
enum WindowChrome {
    static func apply(_ theme: Theme) {
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                window.backgroundColor = theme.uiBg
            }
        }
    }
}
