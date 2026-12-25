import SwiftUI
import DRCore

/// Listening: the voice, its speed, what is marked while it reads, and what happens around it.
@MainActor
struct SettingsListeningPage: View {
    @Environment(AppModel.self) private var model
    @Environment(PurchaseManager.self) private var purchases
    @Environment(SettingsSample.self) private var sample
    @Environment(\.settingsJump) private var jump
    @Environment(\.scenePhase) private var scenePhase

    /// True when the phone only has the basic, flat-sounding voice for this language.
    @State private var onlyBasicVoices = false

    var body: some View {
        let settings = model.settings
        SettingsScaffold { _, _ in
            voiceCard(settings)
                .settingsAnchor(.sample)

            LinkRow(title: Text("Change voice"),
                    detail: NaturalVoiceStore.deviceCanRunIt ? Text("4 natural voices, or your iPhone's")
                                                             : Text("The voices on your device")) {
                model.settingsPage = .voice
            }
            .settingsAnchor(.voice)

            if onlyBasicVoices && NaturalVoice.style(fromVoiceId: settings.voiceId) == nil {
                SmallPrint(Text("Does the voice sound robotic? Open iPhone Settings > Accessibility > Read & Speak (or Spoken Content) > Voices, and download an Enhanced or Premium voice. Lagom then uses it."))
            }

            speed(settings)
                .settingsAnchor(.speed)

            highlight(settings)
                .settingsAnchor(.highlight)

            VStack(alignment: .leading, spacing: 8) {
                SettingsGroupTitle(title: Text("Sleep timer"),
                                   detail: Text("Listening stops by itself after this long. You can change it while listening."),
                                   needsPlus: !purchases.isPlus)
                SettingsMinutePills(options: SettingsListeningOptions.sleepTimer, current: settings.sleepTimerMinutes) { minutes in
                    // "Off" is always free.
                    if minutes > 0 && !purchases.isPlus {
                        model.showPlus(.sleepTimer) { model.settings.sleepTimerMinutes = minutes }
                    } else {
                        model.settings.sleepTimerMinutes = minutes
                    }
                }
            }
            .settingsAnchor(.sleepTimer)

            LinkRow(title: Text("Lock Screen"), detail: Text("Play and pause from the Lock Screen"),
                    needsPlus: !purchases.isPlus) {
                model.settingsPage = .lockScreen
            }
            .settingsAnchor(.lockScreen)

            LinkRow(title: Text("Your own voice"), detail: Text("Personal Voice, recorded by you"),
                    needsPlus: !purchases.isPlus) {
                jump.wrappedValue = .personalVoice
                model.settingsPage = .voice
            }

            OnOffRow(title: Text("Describe pictures"), detail: Text("Reads a short description aloud"),
                     isOn: settings.listenPictures) {
                model.settings.listenPictures.toggle()
            }
            .settingsAnchor(.describePictures)
        }
        .onAppear(perform: refresh)
        .onChange(of: scenePhase) { _, phase in
            // Back from iOS Settings, where a better voice may have been downloaded.
            if phase == .active { refresh() }
        }
    }

    private func refresh() {
        onlyBasicVoices = VoiceCatalog.hasOnlyBasicVoices(for: AppLanguage.code)
    }

    private func voiceCard(_ settings: ReaderSettings) -> some View {
        let natural = NaturalVoice.style(fromVoiceId: settings.voiceId) != nil && NaturalVoiceStore.shared.isInstalled
        return AreaCard {
            RowStack {
                IconTile(symbol: "speaker.wave.2")
                RowWords(title: Text(verbatim: SettingsNames.voice(settings.voiceId)),
                         detail: natural ? Text("Runs on your phone. Your text never leaves it.")
                                         : Text("A voice on your device"),
                         onTint: true)
            }
            .accessibilityElement(children: .combine)
            AreaButton(sample.isPlaying ? Text("Stop sample") : Text("Hear a sample"),
                       symbol: sample.isPlaying ? "stop.fill" : "play.fill") {
                if sample.isPlaying {
                    sample.stop()
                } else {
                    sample.play(settings: model.settings, isPlus: purchases.isPlus)
                }
            }
        }
    }

    /// Speeds above the free rate are Plus, said before the tap; the offer comes when one is chosen.
    private func speed(_ settings: ReaderSettings) -> some View {
        let range = SettingsSpeed.range
        let rate = settings.ttsRate
        return VStack(alignment: .leading, spacing: 6) {
            StepRow(title: Text("Speaking speed"),
                    value: Text("\(rate, format: .number.precision(.fractionLength(1...2)))\u{00D7}"),
                    canLess: SettingsStep.canDecrease(rate, lower: range.lowerBound),
                    canMore: SettingsStep.canIncrease(rate, upper: range.upperBound),
                    onLess: { model.settings.ttsRate = SettingsSpeed.moved(rate, by: -1) },
                    onMore: {
                        let next = SettingsSpeed.moved(rate, by: 1)
                        if SettingsSpeed.isPlus(next) && !purchases.isPlus {
                            model.showPlus(.fastSpeech) { model.settings.ttsRate = next }
                        } else {
                            model.settings.ttsRate = next
                        }
                    })
            SmallPrint(Text("1.0\u{00D7} is the voice's normal pace."))
            if !purchases.isPlus {
                RowStack(spacing: 10) {
                    PlusTag()
                    SmallPrint(Text("Speeds above 1.25\u{00D7} are part of Lagom Plus."))
                }
            }
        }
    }

    private func highlight(_ settings: ReaderSettings) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsGroupTitle(title: Text("Highlight while listening"),
                               detail: Text("Steady marks that follow the voice. They never flash."))
                .padding(.bottom, 6)
            ForEach(HighlightMode.allCases, id: \.self) { mode in
                ChoiceRow(title: name(mode), detail: detail(mode), selected: settings.highlightMode == mode) {
                    model.settings.highlightMode = mode
                }
            }
        }
    }

    private func name(_ mode: HighlightMode) -> Text {
        switch mode {
        case .sentenceAndWord: return Text("Sentence and word")
        case .word: return Text("Word")
        case .sentence: return Text("Sentence")
        case .off: return Text("Off")
        }
    }

    private func detail(_ mode: HighlightMode) -> Text {
        switch mode {
        case .sentenceAndWord: return Text("A soft band under the sentence, and a steady mark on the word being said.")
        case .word: return Text("Only the word being said.")
        case .sentence: return Text("Only the sentence being said.")
        case .off: return Text("No highlight. Just listen.")
        }
    }
}
