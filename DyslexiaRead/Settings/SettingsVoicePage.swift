import AVFoundation
import SwiftUI
import DRCore

/// The voices: those on the device, the free natural voice with its download, and the person's own voice.
/// Choosing a voice plays a sample of it.
@MainActor
struct SettingsVoicePage: View {
    @Environment(AppModel.self) private var model
    @Environment(PurchaseManager.self) private var purchases
    @Environment(SettingsSample.self) private var sample
    @Environment(\.drTheme) private var theme
    @Environment(\.scenePhase) private var scenePhase

    @State private var voices: [SettingsVoice] = []
    @State private var personalAccess: PersonalVoiceAccess = .notDetermined
    /// "Remove the download" was tapped and waits for a second tap.
    @State private var asksToRemove = false

    private var store: NaturalVoiceStore { NaturalVoiceStore.shared }

    var body: some View {
        SettingsScaffold(pinned: { hearBar }) { _, _ in
            voiceList
                .settingsAnchor(.voiceList)
            VStack(alignment: .leading, spacing: 0) {
                if NaturalVoiceStore.deviceCanRunIt { naturalVoice }
            }
            .settingsAnchor(.naturalVoice)
            personalVoice
                .settingsAnchor(.personalVoice)
        }
        .onAppear(perform: refresh)
        .onChange(of: scenePhase) { _, phase in
            // Back from iOS Settings (a voice may have been recorded or allowed there).
            if phase == .active { refresh() }
        }
    }

    private func refresh() {
        voices = SettingsVoices.available()
        personalAccess = SettingsPersonalVoice.access()
    }

    private var hearBar: some View {
        SettingsHearBar(name: Text(verbatim: SettingsNames.voice(model.settings.voiceId)), symbol: "speaker.wave.2",
                        isPlaying: sample.isPlaying) {
            if sample.isPlaying {
                sample.stop()
            } else {
                sample.play(settings: model.settings, isPlus: purchases.isPlus)
            }
        }
    }

    private var naturalStyle: String? {
        store.isInstalled ? NaturalVoice.style(fromVoiceId: model.settings.voiceId) : nil
    }

    /// The iPhone voice that is in use; nil for the device's default and while a natural voice is chosen.
    private var effectiveId: String? {
        if naturalStyle != nil { return model.settings.voiceId }
        return SettingsVoices.effectiveId(model.settings.voiceId, in: voices)
    }

    private func choose(_ id: String?) {
        model.settings.voiceId = id
        sample.play(settings: model.settings, isPlus: purchases.isPlus)
    }

    // MARK: Voices on the device

    private var voiceList: some View {
        VStack(alignment: .leading, spacing: 0) {
            ChoiceRow(title: Text("Device default"), selected: effectiveId == nil) { choose(nil) }
            ForEach(voices) { voice in
                ChoiceRow(title: Text(verbatim: voice.name),
                          detail: voice.isPersonal ? Text("Your own voice") : Text(verbatim: voice.languageDescription),
                          selected: effectiveId == voice.id) {
                    // Only the person's own voice needs Plus.
                    if voice.isPersonal && !purchases.isPlus {
                        model.showPlus(.personalVoice) { choose(voice.id) }
                    } else {
                        choose(voice.id)
                    }
                } lead: {
                    if voice.isPersonal && !purchases.isPlus { PlusTag() }
                }
            }
        }
    }

    // MARK: Natural voice

    private var naturalVoice: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsGroupTitle(title: Text("Natural voice"),
                               detail: Text("A free computer-made voice that sounds less robotic. It runs on your phone, so your text never leaves it."))
            if NaturalVoice.language(for: AppLanguage.code) == nil {
                SmallPrint(Text("This voice does not speak your language. Texts in your language are read by your iPhone voice."))
            }
            switch store.state {
            case .notInstalled:
                offer
            case .failed:
                SmallPrint(Text("The download did not finish. Check your connection and try again."))
                offer
            case .downloading(let percent):
                SmallPrint(Text("Downloading the voice."))
                SmallPrint(Text(Double(percent) / 100, format: .percent))
                AreaButton(Text("Cancel"), kind: .line, fillsWidth: false) { store.cancel() }
            case .installed:
                installed
            }
        }
    }

    /// The size and the languages are said before the download, not after it.
    private var offer: some View {
        VStack(alignment: .leading, spacing: 8) {
            SmallPrint(Text("It speaks 31 languages. Norwegian, Catalan, Malay, Chinese, Thai and Hebrew are not among them."))
            SmallPrint(Text("One download of about 400 MB. Wi-Fi is best. Downloading means you agree to the voice license and its rules on use."))
            Link(destination: NaturalVoice.licenseURL) {
                Text("Read the voice license")
                    .font(ChromeFont.label(.subheadline, bold: true))
                    .underline()
                    .foregroundStyle(theme.textColor)
                    .frame(minWidth: AppMetrics.minTarget, minHeight: AppMetrics.minTarget, alignment: .leading)
                    .contentShape(Rectangle())
            }
            AreaButton(Text("Download voice"), symbol: "arrow.down.circle", fillsWidth: false) { store.start() }
        }
    }

    private var installed: some View {
        let chosen = NaturalVoice.style(fromVoiceId: model.settings.voiceId)
        return VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(NaturalVoice.styles.enumerated()), id: \.element) { index, style in
                    ChoiceRow(title: Text("Natural voice \(index + 1)"), selected: chosen == style) {
                        choose(NaturalVoice.voiceId(style: style))
                    }
                }
            }
            SmallPrint(Text("The highlighted word is estimated with this voice. Languages it cannot speak use the iPhone voice."))
            if chosen != nil {
                AreaButton(Text("Use the iPhone voice"), kind: .line, fillsWidth: false) { model.settings.voiceId = nil }
            }
            if asksToRemove {
                RowWords(title: Text("Remove the download?"), detail: Text("You can download the voice again later."))
                    .accessibilityElement(children: .combine)
                WrapRow {
                    AreaButton(Text("Remove"), symbol: "trash", fillsWidth: false, compact: true) {
                        asksToRemove = false
                        sample.stop()
                        if chosen != nil { model.settings.voiceId = nil }
                        store.remove()
                    }
                    AreaButton(Text("Keep"), kind: .line, fillsWidth: false, compact: true) { asksToRemove = false }
                }
            } else {
                AreaButton(Text("Remove the download"), kind: .plain, fillsWidth: false) { asksToRemove = true }
                    .accessibilityHint(Text("Asks you to confirm first"))
            }
        }
    }

    // MARK: Personal Voice

    private var personalCount: Int {
        voices.filter(\.isPersonal).count
    }

    private var status: PersonalVoiceStatus {
        PersonalVoiceStatus.from(access: personalAccess, voiceCount: personalCount)
    }

    /// A button only when there is something to do (allow it, or use the voice that is ready), so nothing that can
    /// be tapped does nothing.
    private var personalVoice: some View {
        let status = self.status
        let title = Text("Use my own voice (Personal Voice)")
        let explanation = Text("Record your voice in iOS Settings > Accessibility > Personal Voice. It stays on this phone.")
        let using = voices.contains { $0.isPersonal && $0.id == effectiveId }
        return VStack(alignment: .leading, spacing: 6) {
            if !purchases.isPlus { PlusTag() }
            if status.canAsk || status.canChoose {
                ChoiceRow(title: title, detail: explanation, selected: using) { usePersonalVoice() }
            } else {
                RowWords(title: title, detail: explanation)
                    .padding(.vertical, 8)
                    .accessibilityElement(children: .combine)
            }
            SmallPrint(stateText(status))
        }
    }

    private func stateText(_ status: PersonalVoiceStatus) -> Text {
        switch status {
        case .unsupported:
            return Text("Personal Voice is not available on this device.")
        case .notAsked:
            return Text("Not allowed yet. Tap to allow this app to use it.")
        case .denied:
            return Text("Not allowed. Check Personal Voice in iOS Settings. Some devices do not support it.")
        case .noneRecorded:
            return Text("Allowed, but no voice found yet. If you just recorded one, open the app again.")
        case .ready:
            return Text("Voices ready to use: \(personalCount)")
        }
    }

    private func usePersonalVoice() {
        // Without Plus, the offer comes before iOS is asked or the voice is chosen.
        guard purchases.isPlus else {
            model.showPlus(.personalVoice) { usePersonalVoice() }
            return
        }
        if status.canAsk {
            SettingsPersonalVoice.request { answer in
                personalAccess = answer
                voices = SettingsVoices.available()
            }
        } else if status.canChoose, let own = voices.first(where: \.isPersonal) {
            choose(own.id)
        }
    }
}
