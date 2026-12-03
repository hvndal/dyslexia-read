import Foundation
import Observation
import AVFoundation
import DRCore

// Voices and the "Hear a sample" button for the Speech section of Settings.
// App target only (AVFoundation). Written without a compiler on this machine: unverified until macOS CI.

/// One installed voice the reader can offer.
struct SettingsVoice: Identifiable, Equatable {
    /// `AVSpeechSynthesisVoice.identifier`, stored in `ReaderSettings.voiceId`.
    let id: String
    /// The voice's own name, for example "Samantha". A proper name, shown as it is.
    let name: String
    /// BCP 47 tag, for example "en-US".
    let language: String
    /// 1 default, 2 enhanced, 3 premium.
    let quality: Int

    /// The voice's language in the device language, for example "English (United States)".
    var languageDescription: String {
        Locale.current.localizedString(forIdentifier: language) ?? language
    }

    /// "en-US" gives "en".
    var languageCode: String {
        Locale(identifier: language).language.languageCode?.identifier ?? "en"
    }
}

enum SettingsVoices {
    /// Voices for the device language and for English, best quality first. English is always included because
    /// most devices have English voices and many texts people read are English.
    static func available() -> [SettingsVoice] {
        let device = AppLanguage.code
        let wanted: Set<String> = [device, "en"]
        let all = AVSpeechSynthesisVoice.speechVoices().map { voice in
            SettingsVoice(
                id: voice.identifier,
                name: voice.name,
                language: voice.language,
                quality: voice.quality.rawValue
            )
        }
        let kept = all.filter { wanted.contains($0.languageCode) }
        return kept.sorted { a, b in
            let ra = rank(a, device: device)
            let rb = rank(b, device: device)
            if ra != rb { return ra < rb }
            if a.quality != b.quality { return a.quality > b.quality }
            if a.language != b.language { return a.language < b.language }
            return a.name.localizedCompare(b.name) == .orderedAscending
        }
    }

    /// 0 for the device language, 1 for English.
    private static func rank(_ voice: SettingsVoice, device: String) -> Int {
        voice.languageCode == device ? 0 : 1
    }

    /// The saved voice if it is still installed, otherwise nil (the reader then uses the system default,
    /// which is also what an unknown identifier gives).
    static func effectiveId(_ saved: String?, in voices: [SettingsVoice]) -> String? {
        guard let saved = saved, voices.contains(where: { $0.id == saved }) else { return nil }
        return saved
    }
}

/// Speaks one short sample so a reader can hear a voice and a speed. Not the reader's speech engine.
@MainActor
@Observable
final class SettingsSpeechSampler: NSObject, AVSpeechSynthesizerDelegate {
    private(set) var isSpeaking = false

    /// Made on first use, because SwiftUI may build a throwaway copy of the screen's state more than once.
    @ObservationIgnored private lazy var synthesizer: AVSpeechSynthesizer = {
        let made = AVSpeechSynthesizer()
        made.delegate = self
        return made
    }()
    @ObservationIgnored private var current: ObjectIdentifier?
    @ObservationIgnored private var hasSynthesizer = false

    override init() {
        super.init()
    }

    /// Speaks `text` with the saved voice (nil is the system default) at the saved speed.
    func speak(_ text: String, voiceId: String?, ttsRate: Double) {
        stop()
        configureAudioSession()
        let utterance = AVSpeechUtterance(string: text)
        if let id = voiceId, let voice = AVSpeechSynthesisVoice(identifier: id) {
            utterance.voice = voice
        }
        utterance.rate = SpeechPlan.avRate(for: ttsRate)
        current = ObjectIdentifier(utterance)
        isSpeaking = true
        hasSynthesizer = true
        synthesizer.speak(utterance)
    }

    func stop() {
        current = nil
        isSpeaking = false
        // `synthesizer` is lazy: a screen that never spoke has nothing to stop.
        if hasSynthesizer, synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }

    /// Stops and hands the audio session back. Call when the screen goes away.
    func shutDown() {
        stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: AVSpeechSynthesizerDelegate

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.finished(id) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.finished(id) }
    }

    // MARK: Private

    /// Only the utterance that is current may clear the flag, so a late "cancel" for the one before it
    /// cannot switch the button back while the new one is playing.
    private func finished(_ id: ObjectIdentifier) {
        if current == id {
            current = nil
            isSpeaking = false
        }
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio)
        try? session.setActive(true)
    }
}
