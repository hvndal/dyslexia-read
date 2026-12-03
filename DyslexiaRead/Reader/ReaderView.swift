// ReaderView.swift
// The paged, zero-motion reader screen. One page is on show at a time. A tap on the right 70% of the page
// turns forward, a tap on the left 30% turns back, and so do the buttons, the keyboard and VoiceOver's
// custom actions. The page swaps instantly: no scrolling, no dragging, no animation.
//
// Listening: the voice keeps going when the screen locks or the app goes to the background (lock screen controls
// in NowPlaying.swift, sleep timer and tired nudge in the view model, strip above the bottom bar in ReaderControls.swift).
//
// Layers, bottom to top: theme background, [grey ruler bar, spoken-word marker, page text, shade/underline/dim], tap zones,
// optional grain (static, only when switched on in Settings), then the bars (top line and bottom controls).
// The text column is `cpl` times the measured average character width, centred, with 24 pt side margins on
// iPhone and 56 pt on iPad. The reading position (the first word of the page) is saved on every page change,
// when the app goes inactive or to the background, and when the reader is left.
//
// App-target code: written for the iOS 17 SDK, unverified until macOS CI.

import SwiftUI
import UIKit
import DRCore

@MainActor
struct ReaderView: View {
    let documentID: UUID
    let model: AppModel
    let library: LibraryModel

    @State private var vm: ReaderViewModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var sizeClass

    /// Space above and below the page inside the page area.
    private static let verticalInset: CGFloat = 16
    /// Distance of the margin guide from the left edge of the column.
    private static let guideGap: CGFloat = 12

    /// What a layout depends on. A change re-typesets the window.
    private struct LayoutKey: Equatable {
        var style: ReaderStyle
        var themeId: String
        var cpl: Int
        var width: CGFloat
        var height: CGFloat
    }

    /// The settings the listening timers and the voice depend on.
    private struct ListenKey: Equatable {
        var tired: Int
        var sleep: Int
        var rate: Double
        var voice: String?
        init(_ s: ReaderSettings) {
            tired = s.tiredNudgeMinutes
            sleep = s.sleepTimerMinutes
            rate = s.ttsRate
            voice = s.voiceId
        }
    }

    init(documentID: UUID, model: AppModel, library: LibraryModel) {
        self.documentID = documentID
        self.model = model
        self.library = library
        _vm = State(initialValue: ReaderViewModel(documentID: documentID, library: library))
    }

    var body: some View {
        let settings = model.settings
        let theme = settings.theme
        let margin = sizeClass == .regular ? Metrics.marginPad : Metrics.marginPhone
        let actions = makeActions(settings)

        ZStack {
            theme.bgColor.ignoresSafeArea()
            pageArea(settings: settings, theme: theme, margin: margin)
            GrainOverlay(settings: settings)
            ReaderKeyAliases(actions: actions, rulerOn: settings.ruler != .off && vm.display != nil)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            ReaderTopBar(theme: theme, glass: settings.glassChrome, title: vm.title, percent: vm.percent,
                         margin: margin, onBack: actions.back)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // The strip always keeps its height, so notes and the sleep button never move the text.
            VStack(spacing: 0) {
                ListenStripView(theme: theme, margin: margin, content: vm.stripContent,
                                sleepMinutes: vm.sleepMinutes, minutesLeft: vm.sleepMinutesLeft,
                                onSleepTimer: { vm.cycleSleepTimer() },
                                onListen: { vm.startListening(settings: settings) },
                                onDismissNudge: { vm.dismissTiredNudge() },
                                onDismissSleepNote: { vm.dismissSleepNote() })
                ReaderBottomBar(theme: theme, glass: settings.glassChrome, margin: margin,
                                isListening: vm.isListening, rulerOn: settings.ruler != .off,
                                hasPage: vm.display != nil, actions: actions)
            }
        }
        .onAppear {
            vm.load()
            vm.applyListeningSettings(settings)
        }
        .onDisappear { vm.teardown() }
        .onChange(of: ListenKey(settings)) { _, _ in vm.applyListeningSettings(model.settings) }
        .onChange(of: scenePhase) { _, phase in
            // Save the place whenever the app is not active, and tell the view model whether anyone is looking
            // (a reading stretch only counts on screen). Speech is NOT stopped on background or lock: the voice
            // keeps going with the screen off, and the lock screen controls work. Only the user, the sleep
            // timer, an interruption or the end of the text stop it.
            if phase != .active { vm.persist() }
            vm.setForeground(phase == .active)
        }
    }

    // MARK: Actions

    private func makeActions(_ settings: ReaderSettings) -> ReaderActions {
        ReaderActions(
            back: {
                vm.teardown()
                model.go(.library)
            },
            previousPage: { vm.previousPage() },
            nextPage: { vm.nextPage() },
            lineUp: { vm.stepLine(-1) },
            lineDown: { vm.stepLine(1) },
            toggleListening: { vm.toggleListening(settings: settings) },
            openSettings: {
                vm.teardown()
                model.go(.settings)
            }
        )
    }

    // MARK: Page area

    private func pageArea(settings: ReaderSettings, theme: Theme, margin: CGFloat) -> some View {
        GeometryReader { geo in
            // Whole points, so a sub-point change in the bars never re-typesets the window.
            let available = CGSize(width: max(1, (geo.size.width - 2 * margin).rounded(.down)),
                                   height: max(1, (geo.size.height - 2 * Self.verticalInset).rounded(.down)))
            let key = LayoutKey(style: ReaderStyle(settings), themeId: settings.themeId, cpl: settings.cpl,
                                width: available.width, height: available.height)
            ZStack(alignment: .top) {
                // Always present, so the layout trigger below has a view to hang on even before a page exists.
                Color.clear.accessibilityHidden(true)
                if vm.isMissing {
                    notice("This text could not be found.", theme: theme, margin: margin)
                } else if let display = vm.display {
                    page(display, settings: settings, theme: theme)
                    tapZones(width: geo.size.width)
                } else if vm.isEmpty {
                    notice("There is nothing to read here.", theme: theme, margin: margin)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
            .onChange(of: key, initial: true) { _, _ in
                vm.configure(settings: settings, available: available)
            }
        }
    }

    /// The page: ruler bar behind, text, then the ruler marks that sit over the text. All three share one
    /// coordinate space (the top left of the column).
    private func page(_ display: PageDisplay, settings: ReaderSettings, theme: Theme) -> some View {
        let width = vm.columnWidth
        let height = vm.pageHeight
        // The lightbox dim is capped again here, whatever the setting holds, so dimmed text stays readable.
        let boxes = Ruler.boxes(mode: settings.ruler, theme: theme, lines: vm.lines, active: vm.activeLine,
                                pageHeight: Double(height), dim: min(settings.lightboxDim, theme.maxDimAlpha))
        return ZStack(alignment: .topLeading) {
            RulerLayer(boxes: boxes, side: .behindText, columnWidth: width, pageHeight: height)
            SpeechMarkerLayer(rects: vm.markerRects, theme: theme, columnWidth: width, pageHeight: height)
            PageTextView(window: display.window, pageIndex: display.pageIndex)
                .id(display.id)
                .frame(width: width, height: height, alignment: .topLeading)
            RulerLayer(boxes: boxes, side: .aboveText, columnWidth: width, pageHeight: height)
        }
        .frame(width: width, height: height, alignment: .topLeading)
        .overlay(alignment: .topLeading) {
            marginGuide(settings: settings, theme: theme, height: height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: display.accessibilityText))
        .accessibilityHint("Use the actions menu to turn the page or move the line.")
        .accessibilityAction(named: Text("Next page")) { vm.nextPage() }
        .accessibilityAction(named: Text("Previous page")) { vm.previousPage() }
        .accessibilityAction(named: Text("Next line")) { vm.stepLine(1) }
        .accessibilityAction(named: Text("Previous line")) { vm.stepLine(-1) }
        .padding(.top, Self.verticalInset)
    }

    /// A faint vertical rule to the left of the column, a place for the eye to return to.
    @ViewBuilder
    private func marginGuide(settings: ReaderSettings, theme: Theme, height: CGFloat) -> some View {
        if settings.marginGuide {
            Rectangle()
                .fill(Color(hex: Contrast.mix(theme.text, theme.bg, alpha: 0.18)))
                .frame(width: 1, height: height)
                .offset(x: -Self.guideGap)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// Right 70% of the page area is "next", left 30% is "previous". Plain taps only, hidden from VoiceOver
    /// (which has the custom actions and the buttons).
    private func tapZones(width: CGFloat) -> some View {
        HStack(spacing: 0) {
            Color.clear
                .contentShape(Rectangle())
                .frame(width: width * 0.3)
                .onTapGesture { vm.previousPage() }
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { vm.nextPage() }
        }
        .accessibilityHidden(true)
    }

    private func notice(_ text: LocalizedStringKey, theme: Theme, margin: CGFloat) -> some View {
        Text(text)
            .font(ChromeFont.serifTitle(.body))
            .foregroundStyle(theme.mutedColor)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, margin)
            .padding(.top, Metrics.sectionGap)
    }
}
