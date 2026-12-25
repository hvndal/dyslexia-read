import SwiftUI
import UIKit
import DRCore

/// The only router. It swaps whole screens instantly. There are no stacks, sheets or transitions.
@MainActor
struct RootView: View {
    let model: AppModel
    let library: LibraryModel
    let study: StudyModel
    var purchases: PurchaseManager = .shared

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var sizeClass

    /// The reader draws its own grain over the page. Every other screen gets grain from here so the
    /// Settings screen shows the real effect while it is being adjusted.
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
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if model.showsTabBar { tabBar(theme, floating: settings.glassChrome) }
                }
                // Under a break or an offer nothing answers, not even to the Escape key.
                .disabled(study.overlay != nil || (model.plusPrompt != nil && !purchases.isPlus))
            if settings.grain && !(isReader && Self.readerDrawsOwnGrain) {
                GrainOverlay(settings: settings)
            }
            // A break and the end of a session come over any screen, also over a page that is being read.
            if let overlay = study.overlay {
                StudyOverlayView(overlay: overlay)
            }
            if let feature = model.plusPrompt, !purchases.isPlus {
                PlusPromptCard(model: model, purchases: purchases, feature: feature, theme: theme)
            }
            // The dimmer lies over everything, so no screen is brighter than the page.
            DimmerScrim(theme: theme, opacity: settings.dimmer)
        }
        .environment(model)
        .environment(library)
        .environment(study)
        .environment(purchases)
        .environment(\.drTheme, theme)
        .environment(\.drAreaStrength, settings.areaColors)
        .environment(\.drGlassChrome, settings.glassChrome)
        .resolvesChromeLook(wanted: settings.glassChrome)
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
            model.isPlus = unlocked
            library.isPlus = unlocked
            study.isPlus = unlocked
            if unlocked { model.plusUnlocked() }
        }
        .onChange(of: model.route) { _, _ in
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
        .onChange(of: study.overlay) { _, _ in
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            study.setFront(phase == .active)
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

    private func tabBar(_ theme: Theme, floating: Bool) -> some View {
        ChromeTabBar(
            theme: theme,
            floating: floating,
            margin: sizeClass == .regular ? AppMetrics.marginPad : ChromeMetrics.barMarginPhone,
            tabs: [
                ChromeTab(id: AppModel.Tab.library, title: LocalizedStringKey("Library"), symbol: "books.vertical", area: .library),
                ChromeTab(id: AppModel.Tab.study, title: LocalizedStringKey("Study"), symbol: "timer", area: .study),
                ChromeTab(id: AppModel.Tab.settings, title: LocalizedStringKey("Settings"), symbol: "gearshape", area: .comfort),
            ],
            selected: model.tab,
            // Covers pass behind the bar in the library. Study and Settings are mostly words, so their bar has a calm strip.
            backdrop: model.route == .library ? .content : .strip,
            onSelect: { model.openTab($0) }
        )
    }

    @ViewBuilder
    private var screen: some View {
        switch model.route {
        case .onboarding:
            OnboardingView()
        case .library:
            LibraryView()
        case .addText:
            AddTextView()
        case .paste:
            PasteView()
        case .gallery:
            GalleryView()
        case .book(let id):
            BookView(bookID: id)
        case .importReport(let id):
            ImportReportView(documentID: id)
        case .reader(let id):
            ReaderView(documentID: id, model: model, library: library, study: study)
                .id(id)
        case .findPlace(let id):
            FindPlaceView(documentID: id)
        case .study:
            StudyView()
        case .ownSession:
            OwnSessionView()
        case .chooseText:
            ChooseTextView()
        case .settings:
            SettingsView()
        case .calibration:
            CalibrationView(model: model)
        case .tryHub:
            TryView()
        case .compare(let topic):
            CompareView(topic: topic)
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
