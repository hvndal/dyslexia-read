import SwiftUI
import DRCore

/// The free natural voice: one download, then choose a voice. It is labelled as computer-made and its licence is
/// shown before the download, as the model's licence requires.
@MainActor
struct SettingsNaturalVoice: View {
    let model: AppModel
    let theme: Theme
    /// Called after a voice is picked, so it can be heard at once.
    let chosenVoice: () -> Void

    init(model: AppModel, theme: Theme, chosen: @escaping () -> Void) {
        self.model = model
        self.theme = theme
        chosenVoice = chosen
    }

    private var store: NaturalVoiceStore { NaturalVoiceStore.shared }
    private var chosen: String? { NaturalVoice.style(fromVoiceId: model.settings.voiceId) }

    var body: some View {
        if NaturalVoiceStore.deviceCanRunIt {
            VStack(alignment: .leading, spacing: 8) {
                SettingsSubheading(
                    theme: theme,
                    title: Text("Natural voice"),
                    note: Text("A free computer-made voice that sounds less robotic. It runs on your phone, so your text never leaves it.")
                )
                switch store.state {
                case .notInstalled:
                    offer
                case .failed:
                    SettingsNote(theme: theme, text: Text("The download did not finish. Check your connection and try again."))
                    offer
                case .downloading(let percent):
                    SettingsNote(theme: theme, text: Text("Downloading the voice."))
                    SettingsNote(theme: theme, text: Text(Double(percent) / 100, format: .percent))
                    Button("Cancel") { store.cancel() }
                        .buttonStyle(ThemedButtonStyle(theme: theme, kind: .quiet))
                case .installed:
                    choices
                }
            }
            .padding(.vertical, 12)
        }
    }

    private var offer: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsNote(theme: theme, text: Text("One download of about 400 MB. Wi-Fi is best. Downloading means you agree to the voice license and its rules on use."))
            Link("Read the voice license", destination: NaturalVoice.licenseURL)
                .font(ChromeFont.label(.subheadline))
                .foregroundStyle(theme.accentColor)
            Button("Download voice") { store.start() }
                .buttonStyle(ThemedButtonStyle(theme: theme, kind: .secondary))
        }
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(NaturalVoice.styles.enumerated()), id: \.element) { index, style in
                Button {
                    model.settings.voiceId = NaturalVoice.voiceId(style: style)
                    chosenVoice()
                } label: {
                    HStack {
                        Text("Natural voice \(index + 1)")
                            .font(ChromeFont.label(.body, bold: chosen == style))
                            .foregroundStyle(theme.textColor)
                        Spacer(minLength: 8)
                        if chosen == style { SettingsSelectedMark(theme: theme) }
                    }
                }
                .buttonStyle(ThemedButtonStyle(theme: theme, kind: .row))
                .accessibilityAddTraits(chosen == style ? .isSelected : [])
            }
            SettingsNote(theme: theme, text: Text("The highlighted word is estimated with this voice. Languages it cannot speak use the iPhone voice."))
                .padding(.top, 8)
            if chosen != nil {
                Button("Use the iPhone voice") { model.settings.voiceId = nil }
                    .buttonStyle(ThemedButtonStyle(theme: theme, kind: .quiet))
            }
            Button("Remove the download") {
                if chosen != nil { model.settings.voiceId = nil }
                store.remove()
            }
            .buttonStyle(ThemedButtonStyle(theme: theme, kind: .quiet))
        }
    }
}
