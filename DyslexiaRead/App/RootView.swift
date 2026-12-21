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
            if let feature = model.plusPrompt, !purchases.isPlus {
                PlusPromptCard(model: model, purchases: purchases, feature: feature, theme: theme)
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
        // Paints this app's own window in the page colour (see WindowPainter).
        .background(WindowPainter(color: theme.uiBg))
        .onChange(of: purchases.isPlus, initial: true) { _, unlocked in
            library.isPlus = unlocked
            if unlocked { model.plusPromptUnlocked() }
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
            OnboardingView(model: model, library: library)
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

/// Paints the window the app is drawn in with the page colour, so no system white or black shows during rotation or
/// while the keyboard moves.
///
/// It must only ever touch that one window. The scene also holds hidden system windows (text effects, keyboard) that
/// sit ABOVE the app once a text has been touched; giving one of those a background covers the whole app with a flat
/// colour.
@MainActor
struct WindowPainter: UIViewRepresentable {
    let color: UIColor

    func makeUIView(context: Context) -> PainterView {
        let view = PainterView()
        view.isUserInteractionEnabled = false
        view.color = color
        return view
    }

    func updateUIView(_ view: PainterView, context: Context) {
        view.color = color
    }

    final class PainterView: UIView {
        var color: UIColor = .clear {
            didSet { window?.backgroundColor = color }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            window?.backgroundColor = color
        }
    }
}
