import SwiftUI
import UIKit
import DRCore

/// "Which page is easier to read?": the same words twice with one difference, five rounds in mixed order, then which one
/// felt easier. It is not a test of a person, and the answers never leave the phone.
struct CompareView: View {
    let topic: CompareTopic

    @Environment(AppModel.self) private var model
    @Environment(PurchaseManager.self) private var purchases
    @Environment(StudyModel.self) private var study
    @Environment(\.drTheme) private var theme
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.scenePhase) private var scenePhase

    @State private var pair: CompareLooks.Pair?
    @State private var plan: [CompareRound] = []
    @State private var answers: [CompareAnswer] = []
    @State private var result: CompareResult?
    @State private var lastAnswer = Date.distantPast
    @State private var voice = SettingsSpeechSampler()

    /// A tap sooner after the last answer than this is the second half of a double tap. It would answer a round unseen.
    private static let doubleTap: TimeInterval = 0.5

    private var language: String {
        LocalizedContent.hasPassages(for: AppLanguage.code) ? AppLanguage.code : "en"
    }

    var body: some View {
        GeometryReader { proxy in
            let margin = sizeClass == .regular ? AppMetrics.marginPad : AppMetrics.marginPhone
            let width = max(160, min(proxy.size.width - margin * 2, 640))
            ScreenScroll {
                if let result {
                    BackButton()
                    resultContent(result, width: width)
                } else {
                    BackButton(title: "Stop")
                    if let pair, answers.count < plan.count {
                        roundContent(pair, plan[answers.count], width: width)
                    }
                }
            }
            // Every round, and the result, starts at its top.
            .id(answers.count)
        }
        .environment(\.drArea, .tryout)
        .onAppear { if pair == nil { start() } }
        .onChange(of: answers.count) { _, count in
            if count > 0 { UIAccessibility.post(notification: .screenChanged, argument: nil) }
        }
        .onDisappear { silence() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { silence() }
        }
    }

    private func start() {
        let fonts = ReaderFont.all.filter {
            $0.supports(language: language) && ReaderFace.isAvailable($0, language: language)
        }.map { $0.id }
        let tries = CompareResult.load().filter { $0.topic == topic }.count
        var random = SystemRandomNumberGenerator()
        pair = CompareLooks.pair(topic, settings: model.settings, fonts: fonts, tries: tries)
        plan = ComparePlan.make(texts: LocalizedContent.compareTexts(for: AppLanguage.code),
                                rounds: CompareLooks.rounds, seed: random.next())
        answers = []
        result = nil
    }

    // MARK: A round

    @ViewBuilder
    private func roundContent(_ pair: CompareLooks.Pair, _ round: CompareRound, width: CGFloat) -> some View {
        let roundNumber: Int = answers.count + 1
        let roundTotal: Int = plan.count
        RowStack(spacing: 12) {
            Text("Which page is easier to read?")
                .font(ChromeFont.serifTitle(.title2))
                .foregroundStyle(theme.textColor)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            Text("\(roundNumber) of \(roundTotal)")
                .font(ChromeFont.label(.body))
                .foregroundStyle(theme.mutedColor)
        }
        let looks = round.firstIsA ? [pair.a, pair.b] : [pair.b, pair.a]
        ForEach(Array(looks.enumerated()), id: \.offset) { index, look in
            if topic == .listening { listeningControls(look, text: round.text) }
            ComparePage(
                number: index + 1,
                text: round.text,
                settings: CompareLooks.applying(look, topic: topic, to: model.settings),
                guide: CompareLooks.guide(look, topic: topic),
                language: language,
                width: width
            )
        }
        RowStack(spacing: 12) {
            AreaButton("1 is easier") { answer(.first) }
            AreaButton("2 is easier") { answer(.second) }
        }
        AreaButton("No difference", kind: .line) { answer(.same) }
        Text("There is no wrong answer.")
            .font(ChromeFont.label(.subheadline))
            .foregroundStyle(theme.mutedColor)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
    }

    /// Above each page of "Read and listen": how to read that one.
    @ViewBuilder
    private func listeningControls(_ look: String, text: String) -> some View {
        Group {
            if look == "listen" {
                Text("Read along while the voice speaks.")
            } else {
                Text("Read this one silently.")
            }
        }
        .font(ChromeFont.label(.body, bold: true))
        .foregroundStyle(theme.textColor)
        .fixedSize(horizontal: false, vertical: true)
        if look == "listen" {
            // One button for both, so VoiceOver stays on it and says the new word.
            AreaButton(voice.isSpeaking ? Text("Stop the voice") : Text("Play the voice"),
                       symbol: voice.isSpeaking ? "stop" : "play", kind: .tint) {
                if voice.isSpeaking { silence() } else { speak(text) }
            }
        }
    }

    /// With the speed the reader has, and its voice when that is one of the iPhone's.
    private func speak(_ text: String) {
        let reader = ReaderFeatures(settings: model.settings, isPlus: purchases.isPlus,
                                    isPersonalVoice: { VoiceCatalog.isPersonalVoice(id: $0) })
        AudioSessionOwner.shared.claim(.wordVoice)
        study.voiceIsSpeaking(true)
        voice.onDone = { [study] in Self.voiceEnded(study) }
        voice.speak(text, voiceId: VoiceCatalog.voice(languageCode: language, preferredId: reader.voiceId)?.identifier,
                    ttsRate: reader.speechRate)
    }

    private func silence() {
        guard voice.isSpeaking else { return }
        voice.stop()
        Self.voiceEnded(study)
    }

    /// The sound of a study session is as loud as before, and other apps get theirs back.
    private static func voiceEnded(_ study: StudyModel) {
        study.voiceIsSpeaking(false)
        AudioSessionOwner.shared.release(.wordVoice)
    }

    private func answer(_ answer: CompareAnswer) {
        let now = Date()
        guard result == nil, answers.count < plan.count, abs(now.timeIntervalSince(lastAnswer)) > Self.doubleTap else { return }
        lastAnswer = now
        silence()
        answers.append(answer)
        guard let pair, answers.count >= plan.count else { return }
        let finished = CompareResult(topic: topic, a: pair.a, b: pair.b, rounds: plan, answers: answers, date: now)
        CompareResult.save(CompareResult.load() + [finished])
        result = finished
    }

    // MARK: The result

    @ViewBuilder
    private func resultContent(_ result: CompareResult, width: CGFloat) -> some View {
        let won = result.winner == "b" ? result.b : result.a
        if result.winner == nil {
            ScreenTitle("They felt the same")
        } else {
            ScreenTitle(CompareNames.feltEasier(won, topic: topic, max(result.forA, result.forB),
                                                of: result.forA + result.forB + result.same))
        }
        // Reading along with a voice does not show on a page.
        if topic != .listening, let sample = plan.first?.text {
            ComparePage(
                text: sample,
                settings: CompareLooks.applying(won, topic: topic, to: model.settings),
                guide: CompareLooks.guide(won, topic: topic),
                onTint: topic == .letters || topic == .spacing,
                language: language,
                width: width
            )
        }
        resultButtons(result)
        ScreenNote("This is what felt good today. It says nothing about how well you read. You can try again whenever you like.")
    }

    @ViewBuilder
    private func resultButtons(_ result: CompareResult) -> some View {
        // Listening is not a setting, so there is nothing to switch.
        if topic == .listening || result.winner == nil {
            AreaButton("Done", symbol: "checkmark") { model.back() }
        } else if result.winner == "b" {
            AreaButton(CompareNames.use(result.b, topic: topic), symbol: "checkmark") {
                model.settings = CompareLooks.applying(result.b, topic: topic, to: model.settings)
                model.back()
            }
            AreaButton(CompareNames.keep(result.a, topic: topic), kind: .line) { model.back() }
        } else {
            AreaButton(CompareNames.keep(result.a, topic: topic), symbol: "checkmark") { model.back() }
        }
    }
}
