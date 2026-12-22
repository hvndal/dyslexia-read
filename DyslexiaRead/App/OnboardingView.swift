import SwiftUI
import DRCore

/// First run, three short steps: watch the intro, say what makes reading hard (the page sets itself up), then start
/// reading a sample text. Every step can be skipped and nothing here is permanent.
@MainActor
struct OnboardingView: View {
    let model: AppModel
    let library: LibraryModel

    @State private var step = 0
    @State private var needs: Set<ReadingNeed> = []
    /// The settings before any answer, so unticking one puts the page back.
    @State private var base: ReaderSettings?

    private var theme: Theme { model.settings.effectiveTheme }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                topBar
                switch step {
                case 0: welcome
                case 1: questions
                default: ready
                }
            }
            .padding(.vertical, AppMetrics.grid * 2)
            .screenMargins()
        }
        .id(step)
        .scrollBounceBehavior(.basedOnSize)
        // The way forward is always on screen, however tall the step is.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            footer
                .screenMargins()
                .padding(.bottom, AppMetrics.grid * 2)
                .background(theme.bgColor)
        }
        .onAppear { if base == nil { base = model.settings } }
    }

    private var topBar: some View {
        HStack {
            if step > 0 {
                Button("Back") { step -= 1 }
                    .buttonStyle(ThemedButtonStyle(theme: theme, kind: .quiet))
            }
            Spacer(minLength: 8)
            Button("Skip") { finish(openSample: false) }
                .buttonStyle(ThemedButtonStyle(theme: theme, kind: .quiet))
        }
    }

    private func title(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(ChromeFont.serifTitle(.largeTitle))
            .foregroundStyle(theme.textColor)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .padding(.top, AppMetrics.grid * 2)
    }

    private func note(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(ChromeFont.label(.body))
            .foregroundStyle(theme.mutedColor)
            .lineSpacing(4)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, AppMetrics.grid)
    }

    private func primary(_ text: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).frame(maxWidth: .infinity)
        }
        .buttonStyle(ThemedButtonStyle(theme: theme, kind: .primary))
        .padding(.top, AppMetrics.grid * 2)
    }

    @ViewBuilder
    private var footer: some View {
        switch step {
        case 0: primary("Next") { step = 1 }
        case 1: primary("Next") { step = 2 }
        default: primary("Start reading") { finish(openSample: true) }
        }
    }

    // MARK: Steps

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 0) {
            title("Reading, made calmer")
            IntroVideo(theme: theme)
                .padding(.top, AppMetrics.grid * 2)
            note("A reading-comfort app. Not a medical device.")
        }
    }

    private var questions: some View {
        VStack(alignment: .leading, spacing: 0) {
            title("What makes reading hard for you?")
            note("Pick any that fit, or none. You can change everything later.")
            VStack(alignment: .leading, spacing: 0) {
                HairlineRule(theme: theme)
                ForEach(ReadingNeed.allCases) { need in
                    needRow(need)
                }
            }
            .padding(.top, AppMetrics.sectionGap)
        }
    }

    private func needRow(_ need: ReadingNeed) -> some View {
        let isOn = needs.contains(need)
        return Button {
            if isOn { needs.remove(need) } else { needs.insert(need) }
            if let base { model.settings = ReadingNeed.settings(for: needs, from: base) }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(theme.accentColor)
                    .accessibilityHidden(true)
                Text(need.label)
                    .font(ChromeFont.label(.body, bold: isOn))
                    .foregroundStyle(theme.textColor)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
        }
        .buttonStyle(ThemedButtonStyle(theme: theme, kind: .row))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var ready: some View {
        VStack(alignment: .leading, spacing: 0) {
            title("Your page is ready")
            note("This is how the reader will set your text.")
            Text("Read one line at a time. Take your time. You can change the page whenever you like.")
                .font(sampleFont)
                .kerning(CGFloat(model.settings.letterEm) * CGFloat(model.settings.sizePt))
                .foregroundStyle(theme.textColor)
                .lineSpacing(CGFloat(model.settings.sizePt) * CGFloat(model.settings.lineHeight - 1))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, AppMetrics.sectionGap)
            if needs.contains(.numbers) {
                note("Press and hold any number to see it in groups and in words.")
                    .padding(.top, AppMetrics.sectionGap)
            }
        }
    }

    private var sampleFont: Font {
        let size = CGFloat(model.settings.sizePt)
        if let name = ReaderFont.byId(model.settings.fontId).regular {
            return Font.custom(name, size: size, relativeTo: .body)
        }
        return Font.system(size: size)
    }

    private func finish(openSample: Bool) {
        model.finishOnboarding()
        if openSample, let sample = library.documents.first {
            model.open(sample.id)
        } else {
            model.go(.library)
        }
    }
}

/// What a person can say is hard. Each answer only moves ordinary settings, all of them in Settings later.
/// No condition is named: this is a comfort app, not a medical one.
enum ReadingNeed: String, CaseIterable, Identifiable {
    case losingPlace, glare, longWords, numbers

    var id: String { rawValue }

    var label: LocalizedStringKey {
        switch self {
        case .losingPlace: return LocalizedStringKey("I lose my place between lines")
        case .glare: return LocalizedStringKey("Bright pages tire my eyes")
        case .longWords: return LocalizedStringKey("Long words are hard to take in")
        case .numbers: return LocalizedStringKey("Numbers are hard to read")
        }
    }

    @MainActor
    static func settings(for needs: Set<ReadingNeed>, from base: ReaderSettings) -> ReaderSettings {
        var s = base
        if needs.contains(.glare) { s = AppModel.firstRunSpacing(Preset.light.applied(to: s)) }
        if needs.contains(.losingPlace) {
            s.cpl = 38
            if !needs.contains(.glare) { s.ruler = .grey }
        }
        if needs.contains(.longWords) {
            s.letterEm = 0.09
            s.lineHeight = 1.7
        }
        s.sanitize()
        return s
    }
}
