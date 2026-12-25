import SwiftUI
import UIKit
import DRCore

/// First start, five steps: a crowded page made calm, what makes reading hard, a font, Pages or Scroll, a first book.
/// "Skip" leaves from every step. Answers stay in memory and are stored once, when the welcome is left, so an app
/// closed half way starts over with nothing changed.
///
/// RootView draws from the stored settings, which do not change here. So the welcome works out the chosen settings
/// itself and hands their page colours to everything inside it.
@MainActor
struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @Environment(LibraryModel.self) private var library
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var step = 1
    /// Step 1: the crowded page has been made calm.
    @State private var calm = false
    @State private var answers = WelcomeAnswers()

    private static let steps = 5

    /// What a new install starts with, in a font that has every letter of the person's language. Somebody who left the
    /// welcome of 1.1 half way starts with what is stored from then.
    private var start: ReaderSettings {
        var settings = model.settings
        settings.fontId = ReaderFont.resolved(id: settings.fontId, for: AppLanguage.code).id
        return settings
    }

    /// The settings being chosen. Nothing is stored from here.
    private var chosen: ReaderSettings { answers.settings(from: start) }

    /// The page with every answer of step 2, which takes the most room.
    private var roomiest: ReaderSettings {
        WelcomeAnswers(needs: Set(WelcomeNeed.allCases), fontID: answers.fontID).settings(from: start).effective()
    }

    private var margin: CGFloat { sizeClass == .regular ? AppMetrics.marginPad : AppMetrics.marginPhone }

    var body: some View {
        let settings = chosen
        let theme = settings.effectiveTheme
        let drawn = settings.effective()
        VStack(spacing: 0) {
            if !typeSize.isAccessibilitySize {
                topBar(theme)
                    .frame(maxWidth: 640)
                    .padding(.horizontal, margin)
                    .padding(.top, 4)
                    .frame(maxWidth: .infinity)
            }
            ScreenScroll {
                // At the largest text sizes pinned buttons would leave no room to read, so they scroll with the page.
                if typeSize.isAccessibilitySize { topBar(theme) }
                page(settings: drawn)
                if typeSize.isAccessibilitySize { footer }
            }
            .id(step)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !typeSize.isAccessibilitySize {
                    footer
                        .frame(maxWidth: 640)
                        .padding(.horizontal, margin)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity)
                        .background(theme.bgColor)
                }
            }
        }
        .background(theme.bgColor.ignoresSafeArea())
        .overlay { GrainOverlay(settings: drawn) }
        .environment(\.drTheme, theme)
        .environment(\.drAreaStrength, drawn.areaColors)
        .environment(\.drArea, .read)
        .onChange(of: step) { _, _ in
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
    }

    // MARK: Top bar

    /// The step stands between the two buttons. Where a language or a text size needs more room, it goes below them, and at
    /// last everything goes below each other, so no word ever covers another.
    private func topBar(_ theme: Theme) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                ZStack(alignment: .leading) {
                    sideRoom
                    back
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                progress(theme)
                    .fixedSize()
                ZStack(alignment: .trailing) {
                    sideRoom
                    skip
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            VStack(spacing: 4) {
                HStack {
                    back
                    Spacer(minLength: 8)
                    skip
                }
                progress(theme)
            }
            VStack(alignment: .leading, spacing: 4) {
                back
                skip
                progress(theme)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // On a new page VoiceOver says the step first, then the ways to leave it.
        .accessibilityElement(children: .contain)
    }

    /// As wide as the wider of the two buttons. On both sides, so the step stays in the middle and in the same place on
    /// every step, also on the first, which has no way back.
    private var sideRoom: some View {
        ZStack {
            HStack(spacing: 4) {
                Image(systemName: "chevron.backward")
                    .imageScale(.medium)
                Text("Back")
            }
            Text("Skip")
                .padding(.horizontal, 4)
        }
        .font(ChromeFont.label(.body, bold: true))
        .fixedSize()
        .hidden()
    }

    @ViewBuilder
    private var back: some View {
        if step > 1 {
            BackButton(title: LocalizedStringKey("Back"), action: { step -= 1 })
        }
    }

    private var skip: some View {
        Button { leave() } label: { Text("Skip") }
            .buttonStyle(AreaButtonStyle(kind: .plain, fillsWidth: false))
    }

    private func progress(_ theme: Theme) -> some View {
        VStack(spacing: 6) {
            Text("Step \(Int(step)) of \(Int(Self.steps))")
                .font(ChromeFont.label(.subheadline))
                .foregroundStyle(theme.mutedColor)
            Painted { paint in
                HStack(spacing: 4) {
                    ForEach(1...Self.steps, id: \.self) { n in
                        Capsule()
                            .fill(n <= step ? paint.ink : theme.borderColor)
                            .frame(width: 22, height: 5)
                    }
                }
            }
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
        .accessibilitySortPriority(1)
    }

    // MARK: Steps

    @ViewBuilder
    private func page(settings: ReaderSettings) -> some View {
        switch step {
        case 1: WelcomeCalmStep(calm: calm, settings: settings)
        case 2: WelcomeNeedsStep(answers: $answers, settings: settings, roomiest: roomiest)
        case 3: WelcomeFontStep(answers: $answers, settings: settings)
        case 4: WelcomeLayoutStep(answers: $answers)
        default:
            WelcomeBooksStep(needs: answers.needs, open: openBook, addText: addText)
        }
    }

    @ViewBuilder
    private var footer: some View {
        VStack(spacing: 4) {
            switch step {
            case 1:
                if calm {
                    AreaButton(Text("Set up my page")) { step = 2 }
                    AreaButton(Text("Not now"), kind: .plain) { leave() }
                } else {
                    AreaButton(Text("Make it calmer")) {
                        calm = true
                        UIAccessibility.post(notification: .screenChanged, argument: nil)
                    }
                    AreaButton(Text("Skip"), kind: .plain) { leave() }
                }
            case 3:
                AreaButton(Text("Next")) { step = 4 }
                AreaButton(Text("They all look the same to me"), kind: .plain) {
                    answers.fontID = nil
                    step = 4
                }
            case 5:
                AreaButton(Text("Go to my Library"), kind: .plain) { leave() }
            default:
                AreaButton(Text("Next")) { step += 1 }
            }
        }
    }

    // MARK: Leaving

    /// The one place that stores the answers. The welcome ends in the library, and `next` goes on from there.
    private func leave(then next: () -> Void = {}) {
        model.finishOnboarding(with: chosen)
        next()
        // A PDF or EPUB that another app handed over during the welcome was read and waits. Its offer comes last, because
        // going to a screen answers an open offer.
        if library.readyFile != nil {
            FileOpener.finish(.failure(.needsPlus), model: model, library: library)
        }
    }

    private func openBook(_ id: String) {
        leave {
            if let document = library.openBook(id) { model.open(document.id) }
        }
    }

    private func addText() {
        leave { model.go(.addText) }
    }
}
