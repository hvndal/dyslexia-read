// ReaderView.swift
// The paged, zero-motion reader screen. One page is on show at a time. A tap on the right 70% of the page
// turns forward, a tap on the left 30% turns back, and so do the buttons, the keyboard and VoiceOver's
// custom actions. The page swaps instantly: no scrolling, no dragging, no animation.
//
// Listening: the voice keeps going when the screen locks or the app goes to the background (lock screen controls
// in NowPlaying.swift, sleep timer and tired nudge in the view model, strip above the bottom bar in ReaderControls.swift).
//
// Layers, bottom to top: theme background, [grey ruler bar, spoken-word marker, page text, shade/underline/dim], the
// touch surface (taps turn the page, press and hold hears a word), optional grain (static: the Comfort filter's, or
// the lab setting), then the bars (top line with the Comfort switch, and bottom controls).
// The text column is `cpl` times the measured average character width, centred, with 24 pt side margins on
// iPhone and 56 pt on iPad. The reading position (the first word of the page) is saved on every page change,
// when the app goes inactive or to the background, and when the reader is left.
//
// Comfort filter (CONTRACT-R3 section 2): everything is drawn from `model.settings.effective()` (ruler, grain, line
// height) and `model.settings.effectiveTheme` (page, chrome, ruler and marker colours). The stored settings are never
// touched, so switching the filter off brings back the exact setup. A switch re-typesets the page only when it
// changes the line height.
//
// Hear a word (CONTRACT-R3 section 4): press and hold a word for 0.35 s, or use VoiceOver's "Hear word at line".
// "Listen now" (`AppModel.listenOnOpen`): the reader starts listening from the page on show as soon as it is laid out.
//
// Round 4 (CONTRACT-R4): what the settings and Lagom Plus allow is worked out once per change as a `ReaderFeatures`
// value (ReaderFeatures.swift; Plus from the app's `PurchaseManager`) and handed to the view model. New here:
// - double-tap a paragraph to listen from the start of the tapped sentence (PageTouch.swift explains the 0.25 s window);
// - the on-screen dimmer: one static scrim over the whole reader, bars included (`DimmerScrim`), drawn last;
// - Labs' One word at a time replaces the whole screen instantly while it is open (OneWordView.swift);
// - without Plus, listening pauses when the app goes to the background (no lock-screen listening).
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
    /// Lagom Plus. RootView puts the shared manager in the environment; the shared one is used if it is missing.
    @Environment(PurchaseManager.self) private var injectedPurchases: PurchaseManager?

    /// The reader draws the on-screen dimmer itself, over its own bars. RootView should not draw a second one over the
    /// reader (same idea as `RootView.readerDrawsOwnGrain`).
    static let drawsOwnDimmer = true

    /// Space above and below the page inside the page area.
    private static let verticalInset: CGFloat = 16
    /// Distance of the margin guide from the left edge of the column.
    private static let guideGap: CGFloat = 12

    /// What a layout depends on. A change asks the view model to lay out again; it re-typesets only when the line height
    /// really drawn (comfort extra and language floor included), the font, the width or the ink colour changed.
    private struct LayoutKey: Equatable {
        var style: ReaderStyle
        /// Labs' bold word starts change glyph widths, so they are part of the layout.
        var boldStarts: Bool
        var textColor: UInt32
        var cpl: Int
        var width: CGFloat
        var height: CGFloat
    }


    init(documentID: UUID, model: AppModel, library: LibraryModel) {
        self.documentID = documentID
        self.model = model
        self.library = library
        _vm = State(initialValue: ReaderViewModel(documentID: documentID, library: library))
    }

    private var isPlus: Bool { (injectedPurchases ?? PurchaseManager.shared).isPlus }

    /// What the settings and Plus allow, worked out from the stored settings.
    private var features: ReaderFeatures {
        ReaderFeatures(settings: model.settings, isPlus: isPlus, isPersonalVoice: { VoiceCatalog.isPersonalVoice(id: $0) })
    }

    var body: some View {
        // The settings as the reader should draw them. With the Comfort filter on, that is the filter's ruler, grain and
        // line height and the tinted, dimmed page. The stored settings are never changed.
        let settings = model.settings.effective()
        let theme = model.settings.effectiveTheme
        let margin = sizeClass == .regular ? Metrics.marginPad : Metrics.marginPhone
        let features = self.features

        Group {
            if let player = vm.oneWord {
                OneWordView(player: player, theme: theme, fontId: settings.fontId, sizePt: settings.sizePt,
                            letterEm: settings.letterEm, margin: margin, glass: settings.glassChrome,
                            onClose: { vm.closeOneWord() })
            } else {
                reader(settings: settings, theme: theme, margin: margin, features: features)
            }
        }
        // The on-screen dimmer: over everything the reader draws, bars and cards included. Static.
        .overlay {
            DimmerScrim(theme: theme, opacity: features.dimmer)
        }
        .onAppear {
            // Features first: "Where was I?" is decided when the document loads.
            vm.apply(features)
            vm.load()
            // "Listen now" from the Paste screen: take the request once and clear it at once, so it can never carry
            // over to a later visit. The page may not be laid out yet, so the view model starts listening when it is.
            if model.listenOnOpen {
                model.listenOnOpen = false
                vm.listenWhenPageIsReady()
            }
        }
        .onDisappear { vm.teardown() }
        .onChange(of: features) { _, next in vm.apply(next) }
        .onChange(of: scenePhase) { _, phase in
            // Save the place whenever the app is not active, and tell the view model whether anyone is looking
            // (a reading stretch only counts on screen). With Lagom Plus speech is NOT stopped on background or lock:
            // the voice keeps going with the screen off, and the lock screen controls work. Without Plus it pauses.
            if phase != .active { vm.persist() }
            if phase == .background { vm.didEnterBackground() }
            vm.setForeground(phase == .active)
            if phase == .active, vm.takeBackgroundPausePrompt() {
                model.showPlus(.lockScreenListening)
            }
        }
    }

    private func reader(settings: ReaderSettings, theme: Theme, margin: CGFloat, features: ReaderFeatures) -> some View {
        let actions = makeActions(settings)
        return ZStack {
            theme.bgColor.ignoresSafeArea()
            pageArea(settings: settings, theme: theme, margin: margin)
            GrainOverlay(settings: settings)
            ReaderKeyAliases(actions: actions, rulerOn: settings.ruler != .off && vm.display != nil)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            ReaderTopBar(theme: theme, glass: settings.glassChrome, title: vm.title, percent: vm.percent,
                         margin: margin, comfortOn: model.settings.comfortOn,
                         oneWordAvailable: features.oneWordAvailable, hasPage: vm.display != nil,
                         onBack: actions.back, onToggleComfort: actions.toggleComfort,
                         onOneWord: actions.openOneWord)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // The strip always keeps its height, so notes, the sleep button and the Word card never move the text.
            VStack(spacing: 0) {
                ListenStripView(theme: theme, margin: margin, content: vm.stripContent,
                                sleepMinutes: vm.sleepMinutes,
                                recapText: vm.recapText, restPrompt: vm.restPrompt,
                                minutesLeft: vm.sleepMinutesLeft,
                                card: vm.wordCard,
                                cardLook: WordCardLook(fontId: settings.fontId, sizePt: settings.sizePt, letterEm: settings.letterEm),
                                onSleepTimer: {
                                    if features.sleepTimerAllowed {
                                        vm.cycleSleepTimer()
                                    } else {
                                        model.showPlus(.sleepTimer) {
                                            vm.apply(ReaderFeatures(settings: model.settings, isPlus: true,
                                                                    isPersonalVoice: { VoiceCatalog.isPersonalVoice(id: $0) }))
                                            vm.cycleSleepTimer()
                                        }
                                    }
                                },
                                onListen: { vm.startListening(settings: settings) },
                                onDismissNudge: { vm.dismissTiredNudge() },
                                onDismissSleepNote: { vm.dismissSleepNote() },
                                onSayAgain: { vm.sayWordAgain() },
                                onCloseCard: { vm.closeWordCard() },
                                onDismissHint: { vm.dismissWordHint() },
                                onLookUp: { vm.lookUpWord() },
                                onBackFive: { vm.backFiveSeconds() },
                                onContinueRecap: { vm.dismissRecap() },
                                onRestDone: { vm.restDone() })
                ReaderBottomBar(theme: theme, glass: settings.glassChrome, margin: margin,
                                isListening: vm.isListening, rulerOn: settings.ruler != .off,
                                hasPage: vm.display != nil, actions: actions)
            }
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
            },
            toggleComfort: {
                switch ReaderFeatures.comfortTap(comfortOn: model.settings.comfortOn, allowed: features.comfortAllowed) {
                case .toggle:
                    model.settings.comfortOn.toggle()
                case .askForPlus:
                    model.showPlus(.comfortFilter) { model.settings.comfortOn = true }
                }
            },
            openOneWord: { vm.openOneWord() }
        )
    }

    // MARK: Page area

    private func pageArea(settings: ReaderSettings, theme: Theme, margin: CGFloat) -> some View {
        GeometryReader { geo in
            // Whole points, so a sub-point change in the bars never re-typesets the window.
            let available = CGSize(width: max(1, (geo.size.width - 2 * margin).rounded(.down)),
                                   height: max(1, (geo.size.height - 2 * Self.verticalInset).rounded(.down)))
            let key = LayoutKey(style: ReaderStyle(settings), boldStarts: features.boldStarts, textColor: theme.text,
                                cpl: settings.cpl, width: available.width, height: available.height)
            ZStack(alignment: .top) {
                // Always present, so the layout trigger below has a view to hang on even before a page exists.
                Color.clear.accessibilityHidden(true)
                if vm.isMissing {
                    notice("This text could not be found.", theme: theme, margin: margin)
                } else if let display = vm.display {
                    page(display, settings: settings, theme: theme)
                    touchSurface(size: geo.size)
                } else if vm.isEmpty {
                    notice("There is nothing to read here.", theme: theme, margin: margin)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
            .onChange(of: key, initial: true) { _, _ in
                #if DEBUG
                if ShotMode.scene == "listening" { vm.resetShotListeningBeforeLayout() }
                #endif
                vm.configure(settings: settings, textColor: theme.text, available: available, boldStarts: key.boldStarts)
                #if DEBUG
                if ShotMode.scene == "listening" { vm.applyShotListening() }
                else if ShotMode.scene == "word" { vm.applyShotWordCard() }
                #endif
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
            SpeechMarkerLayer(rects: vm.markerRects, bandRects: vm.bandRects, theme: theme,
                              columnWidth: width, pageHeight: height)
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
        .accessibilityAction(named: Text("Hear word at line")) { vm.hearWordAtLine() }
        .accessibilityAction(named: Text("Listen from this line")) { vm.listenFromRulerLine() }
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

    /// One UIKit surface over the whole page area. A tap on the right 70% turns forward, on the left 30% turns back; a
    /// press and hold of 0.35 s on a word opens the Word card; a double-tap on a word listens from its sentence. Hidden from VoiceOver, which has the custom actions
    /// and the buttons.
    private func touchSurface(size: CGSize) -> some View {
        PageTouchSurface(
            onTurn: { zone in
                switch zone {
                case .previous: vm.previousPage()
                case .next: vm.nextPage()
                }
            },
            onPress: { point, areaSize in
                vm.pressWord(atAreaPoint: point, areaSize: areaSize, topInset: Self.verticalInset)
            },
            isOnWord: { point, areaSize in
                vm.isWord(atAreaPoint: point, areaSize: areaSize, topInset: Self.verticalInset)
            },
            onDoubleTap: { point, areaSize in
                vm.listenFromSentence(atAreaPoint: point, areaSize: areaSize, topInset: Self.verticalInset)
            })
            .frame(width: size.width, height: size.height)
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
