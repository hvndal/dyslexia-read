// ReaderView.swift
// The reader: the text as pages or as one long scroll, with a row above it, a strip and a bar below it. Nothing moves by
// itself: a page turn, a jump and every panel are there at once.
//
// Layers, bottom to top: page colour, the text with its guides (`PagedReader` or `ScrollReader`), grain, the bars, the panel
// behind "Settings". The on-screen dimmer, the breaks of a session and the Plus offer lie over the reader in RootView.
//
// Everything is drawn from `settings.effective()` and `effectiveTheme`, so the Comfort filter never changes a stored setting.
// What the settings and Lagom Plus allow is worked out once per change as a `ReaderFeatures` value.
//
// The strip and the bars keep their height, whatever they show, so nothing but the settings and the size of the window ever
// lays the text out again.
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
    let study: StudyModel

    @State private var vm: ReaderViewModel
    /// The panel behind "Settings" is open. The settings from before.
    @State private var beforePanel: ReaderSettings?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Lagom Plus. RootView puts the shared manager in the environment; the shared one is used if it is missing.
    @Environment(PurchaseManager.self) private var injectedPurchases: PurchaseManager?

    /// Space above and below the text inside its area.
    private static let verticalInset: CGFloat = 16

    /// What a layout depends on. The view model lays out again only when a line would really move.
    private struct LayoutKey: Equatable {
        var style: ReaderStyle
        /// Labs' bold word starts change the widths of letters.
        var boldStarts: Bool
        var layout: ReadingLayout
        var showPictures: Bool
        var captionRoom: CGFloat
        var textColor: UInt32
        var cpl: Int
        var available: CGSize
    }

    init(documentID: UUID, model: AppModel, library: LibraryModel, study: StudyModel) {
        self.documentID = documentID
        self.model = model
        self.library = library
        self.study = study
        _vm = State(initialValue: ReaderViewModel(documentID: documentID, library: library, study: study,
                                                  recordPace: { words, seconds in model.pace.record(words: words, seconds: seconds) }))
    }

    private var isPlus: Bool { (injectedPurchases ?? PurchaseManager.shared).isPlus }

    private func features(isPlus: Bool) -> ReaderFeatures {
        ReaderFeatures(settings: model.settings, isPlus: isPlus, isPersonalVoice: { VoiceCatalog.isPersonalVoice(id: $0) })
    }

    var body: some View {
        let settings = model.settings.effective()
        let theme = model.settings.effectiveTheme
        let margin = sizeClass == .regular ? Metrics.marginPad : Metrics.marginPhone
        let features = features(isPlus: isPlus)

        Group {
            if let player = vm.oneWord {
                OneWordView(player: player, theme: theme, fontId: settings.fontId, sizePt: settings.sizePt,
                            letterEm: settings.letterEm, margin: margin, glass: settings.glassChrome,
                            onClose: { vm.closeOneWord() })
            } else {
                reader(settings: settings, theme: theme, margin: margin, features: features)
            }
        }
        .environment(\.drArea, .read)
        .onAppear {
            // Features first: "Where was I?" is decided when the document loads.
            vm.apply(features)
            vm.load()
            // Take the wish to listen once and clear it at once, so it can never carry over to a later visit.
            if model.listenOnOpen {
                model.listenOnOpen = false
                vm.listenWhenPageIsReady()
            }
        }
        .onDisappear { vm.leave(returning: model.history.contains(.reader(documentID))) }
        .onChange(of: features) { _, next in vm.apply(next) }
        .onChange(of: study.isFinishing) { _, _ in vm.studyChanged() }
        .onChange(of: study.overlay) { _, _ in vm.studyChanged() }
        .onChange(of: study.isRunning) { _, _ in vm.studyChanged() }
        .onChange(of: scenePhase) { _, phase in
            // First the place, then the disk: the app may be ended at any time from here on.
            if phase != .active { vm.save() }
            if phase == .background { vm.didEnterBackground() }
            vm.setForeground(phase == .active)
            if phase == .active, vm.takeBackgroundPausePrompt() { offerLockScreen() }
        }
    }

    private func reader(settings: ReaderSettings, theme: Theme, margin: CGFloat, features: ReaderFeatures) -> some View {
        let actions = makeActions(features)
        let guide = settings.ruler != .off && vm.hasPage && !vm.isFinished
        let panelOpen = beforePanel != nil
        return ZStack {
            theme.bgColor.ignoresSafeArea()
            textArea(settings: settings, theme: theme, margin: margin, features: features)
            GrainOverlay(settings: settings)
            if !panelOpen {
                ReaderKeyAliases(actions: actions, rulerOn: guide, lineArrows: true,
                                 onOneWord: features.oneWordAvailable && vm.hasPage ? actions.openOneWord : nil)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            ReaderTopRow(theme: theme, margin: margin, backTitle: model.backTitle, place: place, placeSpoken: placeSpoken,
                         placeHint: study.isRunning ? Text("Shows the buttons of the study session")
                                                    : Text("Shows chapters, saved places and search"),
                         comfortOn: model.settings.comfortOn, onBack: actions.back, onPlace: openPlace,
                         onComfort: actions.toggleComfort)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                ReaderStrip(theme: theme, margin: margin, content: stripContent(settings: settings, features: features, guide: guide),
                            actions: stripActions(features))
                ReaderBar(theme: theme, glass: settings.glassChrome, margin: margin, isListening: vm.isListening,
                          hasPage: vm.hasPage, onPrevious: actions.previousPage, onNext: actions.nextPage,
                          onListen: actions.toggleListening, onSettings: actions.openSettings)
            }
        }
        // Escape and VoiceOver belong to the panel while it is open.
        .disabled(panelOpen)
        .accessibilityHidden(panelOpen)
        .accessibilityAction(.magicTap) { actions.toggleListening() }
        .overlay {
            if panelOpen {
                QuickSettings(theme: theme, settings: model.settings,
                              onChange: { next in
                                  vm.touched()
                                  model.settings = next
                              },
                              onFont: { openSettings(.fonts) },
                              onAllSettings: { openSettings(.menu) },
                              onOneWord: features.oneWordAvailable && vm.hasPage ? {
                                  closePanel()
                                  vm.openOneWord()
                              } : nil,
                              onDone: closePanel)
            }
        }
    }

    // MARK: The top row

    private var place: String {
        study.isRunning ? ReaderWords.sessionPlace(percent: vm.percent, minutesLeft: study.minutesLeft)
                        : ReaderWords.place(chapter: vm.chapterNumber, percent: vm.percent)
    }

    private var placeSpoken: String {
        var parts = [ReaderWords.percentRead(vm.percent)]
        if study.isRunning {
            if let minutes = study.minutesLeft { parts.append(ReaderWords.minutesLeft(minutes)) }
        } else if let chapter = vm.chapterNumber {
            parts.insert(ReaderWords.chapterName(chapter), at: 0)
        }
        return parts.joined(separator: ", ")
    }

    private func openPlace() {
        if study.isRunning {
            vm.toggleSessionTools()
        } else {
            vm.save()
            model.go(.findPlace(documentID))
        }
    }

    // MARK: Actions

    private func makeActions(_ features: ReaderFeatures) -> ReaderActions {
        ReaderActions(
            back: {
                vm.save()
                model.back()
            },
            previousPage: { vm.previousPage() },
            nextPage: { vm.nextPage() },
            lineUp: { vm.stepLine(-1) },
            lineDown: { vm.stepLine(1) },
            toggleListening: { vm.toggleListening(fromGuide: model.settings.effective().ruler != .off) },
            openSettings: {
                vm.panelOpened()
                beforePanel = model.settings
            },
            toggleComfort: {
                vm.touched()
                let before = model.settings
                model.settings.comfortOn.toggle()
                vm.offerPutBack(before, message: model.settings.comfortOn ? String(localized: "Comfort on")
                                                                          : String(localized: "Comfort off"))
            },
            openOneWord: { vm.openOneWord() }
        )
    }

    private func closePanel() {
        guard let before = beforePanel else { return }
        beforePanel = nil
        vm.touched()
        guard LookChangeRule.differs(before, model.settings) else { return }
        let drawn = model.settings.effective()
        vm.offerPutBack(before, message: ReaderWords.changedLook(font: SettingsNames.font(drawn.fontId),
                                                                 points: drawn.sizePt))
    }

    private func openSettings(_ page: SettingsPage) {
        beforePanel = nil
        vm.save()
        model.openSettings(page)
    }

    /// The voice stopped because the screen went off. With Plus it goes on where it stopped, also when Plus was bought on its
    /// own screen: then another reader is on the way, and it begins there.
    private func offerLockScreen() {
        model.showPlus(.lockScreenListening) {
            if vm.hasLeft {
                model.listenOnOpen = true
            } else {
                vm.apply(self.features(isPlus: true))
                vm.startListening()
            }
        }
    }

    // MARK: The strip

    private func stripContent(settings: ReaderSettings, features: ReaderFeatures, guide: Bool) -> ReaderStripContent {
        switch vm.strip(guide: guide) {
        case .wordCard:
            guard let card = vm.wordCard else { return .empty }
            return .word(card, WordCardLook(fontId: settings.fontId, sizePt: settings.sizePt, letterEm: settings.letterEm))
        case .timeForBreak: return .note(.timeForBreak)
        case .sessionTools:
            return .session(ReaderSessionTools(soundName: study.chosenSound.map { SettingsNames.soundString($0) },
                                               paused: study.isPaused))
        case .backToVoice: return .note(.backToVoice)
        case .listening:
            return .listening(ReaderListeningTools(speed: features.speechRate, sleepMinutes: vm.sleepMinutes,
                                                   sleepMinutesLeft: vm.sleepMinutesLeft,
                                                   sleepNeedsPlus: !features.sleepTimerAllowed))
        case .putBack: return .note(.putBack(message: vm.lookChange?.message ?? ""))
        case .recap: return .recap(vm.recapText ?? "")
        case .rest:
            guard let prompt = vm.restPrompt else { return .empty }
            return .note(.rest(prompt))
        case .sleepEnded: return .note(.sleepEnded)
        case .tiredEyes: return .note(.tiredEyes)
        case .wordHint: return .note(.wordHint)
        case .lines: return .lines(enabled: vm.hasPage)
        case .nothing: return .empty
        }
    }

    private func stripActions(_ features: ReaderFeatures) -> ReaderStripActions {
        var actions = ReaderStripActions()
        actions.lineUp = { vm.stepLine(-1) }
        actions.lineDown = { vm.stepLine(1) }
        actions.backFive = { vm.backFiveSeconds() }
        actions.speed = {
            vm.touched()
            model.settings.ttsRate = ReaderSteps.speed(after: features.speechRate, isPlus: features.isPlus)
        }
        actions.sleep = {
            guard !features.sleepTimerAllowed else { return vm.cycleSleepTimer() }
            model.showPlus(.sleepTimer) {
                vm.apply(self.features(isPlus: true))
                vm.cycleSleepTimer()
            }
        }
        actions.sound = {
            vm.touched()
            study.choose(ReaderSteps.sound(after: study.chosenSound, isPlus: features.isPlus))
        }
        actions.pauseSession = {
            vm.touched()
            if study.isPaused { study.resume() } else { study.pause() }
        }
        actions.endSession = {
            vm.touched()
            study.stop()
        }
        actions.note = { kind in
            switch kind {
            case .putBack:
                if let before = vm.lookChange?.before { model.settings = LookChangeRule.putBack(before, in: model.settings) }
                vm.forgetLookChange()
            case .backToVoice: vm.backToVoice()
            case .timeForBreak: vm.takeBreak()
            case .tiredEyes, .sleepEnded: vm.startListening(fromGuide: model.settings.effective().ruler != .off)
            case .wordHint: vm.dismissWordHint()
            case .rest: vm.restDone()
            }
        }
        actions.dismissNote = { kind in
            switch kind {
            case .tiredEyes: vm.dismissTiredNudge()
            case .sleepEnded: vm.dismissSleepNote()
            default: break
            }
        }
        actions.continueRecap = { vm.dismissRecap() }
        actions.sayAgain = { vm.sayWordAgain() }
        actions.lookUp = { vm.lookUpWord() }
        actions.listenFromLine = { vm.listenFromCardLine() }
        actions.closeCard = { vm.closeWordCard() }
        return actions
    }

    // MARK: The text

    private func textArea(settings: ReaderSettings, theme: Theme, margin: CGFloat, features: ReaderFeatures) -> some View {
        GeometryReader { geo in
            // Whole points, so a change by a fraction never lays the text out again.
            let available = CGSize(width: max(1, (geo.size.width - 2 * margin).rounded(.down)),
                                   height: max(1, (geo.size.height - 2 * Self.verticalInset).rounded(.down)))
            let captionRoom = PictureView.captionRoom(for: typeSize)
            let key = LayoutKey(style: ReaderStyle(settings), boldStarts: features.boldStarts, layout: settings.layout,
                                showPictures: settings.showPictures, captionRoom: captionRoom, textColor: theme.text,
                                cpl: settings.cpl, available: available)
            // The stack is always there, so the layout trigger has a view to hang on before the first page exists.
            ZStack(alignment: .top) { text(settings: settings, theme: theme, margin: margin, viewport: available.height) }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                .onChange(of: key, initial: true) { _, _ in
                    vm.configure(settings: settings, textColor: theme.text, available: available, captionRoom: captionRoom)
                    #if DEBUG
                    if ShotMode.scene == "listening" { vm.applyShotListening() }
                    else if ShotMode.scene == "word" { vm.applyShotWordCard() }
                    #endif
                }
        }
    }

    @ViewBuilder
    private func text(settings: ReaderSettings, theme: Theme, margin: CGFloat, viewport: CGFloat) -> some View {
        if vm.isMissing {
            notice("This text could not be found.", theme: theme, margin: margin)
        } else if vm.isEmpty {
            notice("There is nothing to read here.", theme: theme, margin: margin)
        } else if vm.isFinished {
            endCard(theme)
        } else if vm.hasPage {
            surface(look: look(settings, theme), viewport: viewport)
        } else {
            Color.clear.accessibilityHidden(true)
        }
    }

    private func endCard(_ theme: Theme) -> some View {
        EndCard(theme: theme, title: vm.title, onReadAgain: { vm.readAgain() }, onBackToLibrary: {
            vm.save()
            model.openTab(.library)
        })
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func surface(look: ScrollLook, viewport: CGFloat) -> some View {
        switch vm.shown {
        case .pages(let pages):
            PagedReader(vm: vm, pages: pages, look: look, inset: Self.verticalInset)
        case .scroll(let scroll):
            ScrollReader(surface: scroll, look: look, inset: Self.verticalInset, viewport: viewport)
        }
    }

    private func look(_ settings: ReaderSettings, _ theme: Theme) -> ScrollLook {
        // The dim is capped again here, whatever the setting holds, so dimmed text stays readable.
        ScrollLook(theme: theme, ruler: settings.ruler, dim: min(settings.lightboxDim, theme.maxDimAlpha),
                   veiled: PictureView.softens(setting: settings.softPictures, darkPage: theme.dark, comfortOn: settings.comfortOn),
                   marginGuide: settings.marginGuide)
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
