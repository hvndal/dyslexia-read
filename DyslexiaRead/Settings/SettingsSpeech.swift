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
    /// True for a voice the person recorded on this phone (Personal Voice).
    let isPersonal: Bool

    /// The voice's language in the device language, for example "English (United States)".
    var languageDescription: String {
        Locale.current.localizedString(forIdentifier: language) ?? language
    }

    /// "en-US" gives "en".
    var languageCode: String {
        Locale(identifier: language).language.languageCode?.identifier ?? "en"
    }
}

/// Personal Voice access and the voices behind it (iOS 17 and later). docs/CONTRACT-R3.md section 5.
///
/// Personal Voice is the person's own voice, recorded on this phone in iOS Settings > Accessibility > Personal
/// Voice. It stays on the phone. Apps may only use it after the person allows it, which is asked on demand and
/// never at launch. No network voices, no cloning of anyone else.
/// The Info.plist needs `NSPersonalVoiceUsageDescription` (project.yml, lead) or the question cannot be shown.
enum SettingsPersonalVoice {
    /// What the system says now. Systems before iOS 17 have no Personal Voice.
    static func access() -> PersonalVoiceAccess {
        guard #available(iOS 17.0, *) else { return .unsupported }
        return map(AVSpeechSynthesizer.personalVoiceAuthorizationStatus)
    }

    /// Shows the system permission question once. `completion` runs on the main actor with the answer.
    /// A person who already answered gets the same answer straight back, without a second question.
    static func request(completion: @escaping @MainActor (PersonalVoiceAccess) -> Void) {
        guard #available(iOS 17.0, *) else {
            completion(.unsupported)
            return
        }
        AVSpeechSynthesizer.requestPersonalVoiceAuthorization { status in
            let answer = map(status)
            Task { @MainActor in completion(answer) }
        }
    }

    @available(iOS 17.0, *)
    private static func map(_ status: AVSpeechSynthesizer.PersonalVoiceAuthorizationStatus) -> PersonalVoiceAccess {
        switch status {
        case .notDetermined: return .notDetermined
        case .denied: return .denied
        case .unsupported: return .unsupported
        case .authorized: return .authorized
        @unknown default: return .unsupported
        }
    }

    /// True when `voice` is one of the person's own recorded voices.
    static func isPersonal(_ voice: AVSpeechSynthesisVoice) -> Bool {
        guard #available(iOS 17.0, *) else { return false }
        return voice.voiceTraits.contains(.isPersonalVoice)
    }
}

enum SettingsVoices {
    /// Voices for the device language and for English, best first, plus the person's own voices (which appear
    /// in the system's list only once Personal Voice is allowed). English is always included because most
    /// devices have English voices and many texts people read are English.
    ///
    /// Order: own voices, then the device language, then English; inside a group premium before enhanced before
    /// default (the same quality order the reader uses), then by language and name.
    static func available() -> [SettingsVoice] {
        let device = AppLanguage.code
        let wanted: Set<String> = [device, "en"]
        let all = AVSpeechSynthesisVoice.speechVoices().map { voice in
            SettingsVoice(
                id: voice.identifier,
                name: voice.name,
                language: voice.language,
                quality: voice.quality.rawValue,
                isPersonal: SettingsPersonalVoice.isPersonal(voice)
            )
        }
        // A recorded voice speaks the language it was recorded in, so it is kept whichever language that is.
        let kept = all.filter { $0.isPersonal || wanted.contains($0.languageCode) }
        return kept.sorted { a, b in
            let ra = rank(a, device: device)
            let rb = rank(b, device: device)
            if ra != rb { return ra < rb }
            if a.quality != b.quality { return a.quality > b.quality }
            if a.language != b.language { return a.language < b.language }
            return a.name.localizedCompare(b.name) == .orderedAscending
        }
    }

    /// 0 for the person's own voices, 1 for the device language, 2 for English.
    private static func rank(_ voice: SettingsVoice, device: String) -> Int {
        if voice.isPersonal { return 0 }
        return voice.languageCode == device ? 1 : 2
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
