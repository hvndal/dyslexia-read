import Foundation
import Observation
import AVFoundation
import DRCore

// Voices and the "Hear a sample" button for the Listening and Voice pages of Settings.
//
// The list of voices, its order and the Personal Voice permission all come from the reader's `VoiceCatalog`
// (Reader/VoiceCatalog.swift, docs/CONTRACT-R3.md section 5), so Settings and the reader can never disagree about
// which voice is which. This file only turns what the catalog returns into rows (`SettingsVoice`) and maps the
// system's Personal Voice answer onto the Foundation-only wording logic in SettingsLogic.swift.
//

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

extension SettingsVoice {
    /// In an extension so the memberwise initialiser stays.
    init(_ voice: AVSpeechSynthesisVoice) {
        self.init(
            id: voice.identifier,
            name: voice.name,
            language: voice.language,
            quality: voice.quality.rawValue,
            isPersonal: VoiceCatalog.isPersonal(voice)
        )
    }
}

/// Personal Voice access (iOS 17 and later). docs/CONTRACT-R3.md section 5.
///
/// Personal Voice is the person's own voice, recorded on this phone in iOS Settings > Accessibility > Personal
/// Voice. It stays on the phone. Apps may only use it after the person allows it, which is asked on demand and
/// never at launch. No network voices, no cloning of anyone else.
///
/// No Info.plist key gates this: Apple documents no usage-description key for
/// `AVSpeechSynthesizer.requestPersonalVoiceAuthorization`, so the question is always asked when the person taps.
/// (An earlier version asked only when an `NSPersonalVoiceUsageDescription` key was present; no project file sets
/// one, so the row always said "not available".) Unverified on a device: check before release that the request
/// shows the system question and does not end the app. Adding such a key to the Info.plist would be harmless.
enum SettingsPersonalVoice {
    /// What the system says now.
    static func access() -> PersonalVoiceAccess {
        map(VoiceCatalog.authorizationStatus)
    }

    /// Shows the system permission question once. `completion` runs on the main actor with the answer.
    /// A person who already answered gets the same answer straight back, without a second question.
    static func request(completion: @escaping @MainActor (PersonalVoiceAccess) -> Void) {
        VoiceCatalog.requestAuthorization { status in
            completion(SettingsPersonalVoice.map(status))
        }
    }

    private static func map(_ status: AVSpeechSynthesizer.PersonalVoiceAuthorizationStatus) -> PersonalVoiceAccess {
        switch status {
        case .notDetermined: return .notDetermined
        case .denied: return .denied
        case .unsupported: return .unsupported
        case .authorized: return .authorized
        @unknown default: return .unsupported
        }
    }
}

enum SettingsVoices {
    /// Voices to offer, best first, in the reader's own order (`VoiceCatalog`): the person's own voices at the top
    /// (they only appear once Personal Voice is allowed, and are kept whichever language they were recorded in),
    /// then the voices of the device language, then English voices. Inside a group premium comes before enhanced
    /// before default. English is always included because many texts people read are English. Joke voices are
    /// left out by the catalog. A voice is listed once.
    static func available() -> [SettingsVoice] {
        let device = AppLanguage.code
        var seen = Set<String>()
        var out: [SettingsVoice] = []
        func add(_ voices: [AVSpeechSynthesisVoice]) {
            for voice in voices where seen.insert(voice.identifier).inserted {
                out.append(SettingsVoice(voice))
            }
        }
        add(VoiceCatalog.personalVoices())
        add(VoiceCatalog.voices(for: device))
        if device != "en" {
            add(VoiceCatalog.voices(for: "en"))
        }
        return out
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

    /// Called when a sample ends by itself or is stopped by the system.
    @ObservationIgnored var onDone: (@MainActor () -> Void)?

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

    /// Speaks `text` with the saved voice (nil is the system default) at the saved speed. The caller claims the
    /// audio session first.
    func speak(_ text: String, voiceId: String?, ttsRate: Double) {
        stop()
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
            onDone?()
        }
    }
}

/// The sample of the Listening and Voice pages: the natural voice when one is chosen and can speak the language,
/// otherwise an iPhone voice. It claims the audio session before it starts and gives it back when it ends.
@MainActor
@Observable
final class SettingsSample {
    private let system = SettingsSpeechSampler()
    @ObservationIgnored private let natural = NaturalSpeaker()
    private var naturalPlaying = false

    var isPlaying: Bool { naturalPlaying || system.isSpeaking }

    private static let englishSample = "This is how the voice sounds at this speed."

    func play(settings: ReaderSettings, isPlus: Bool) {
        // Without giving the audio session back in between: other apps' music would start again for a moment.
        silence()
        // The voice and the speed the reader would really use, with and without Plus.
        let reader = ReaderFeatures(settings: settings, isPlus: isPlus,
                                    isPersonalVoice: { VoiceCatalog.isPersonalVoice(id: $0) })
        let rate = reader.speechRate
        let device = AppLanguage.code
        AudioSessionOwner.shared.claim(.settingsSample)
        if NaturalVoiceStore.shared.isInstalled, let style = NaturalVoice.style(fromVoiceId: reader.voiceId),
           let language = NaturalVoice.language(for: device) {
            naturalPlaying = true
            natural.onFinish = { [weak self] in self?.stop() }
            natural.onInterrupted = { [weak self] in self?.stop() }
            let words = String(localized: "This is how the voice sounds at this speed.")
                .split(separator: " ").map(String.init)
            natural.start(words: words, language: language, style: style, rate: rate)
            return
        }
        // Said in the language of the voice: the device language, or English for an English voice.
        let voice = reader.voiceId.flatMap { AVSpeechSynthesisVoice(identifier: $0) }
        let english = (voice?.language.hasPrefix("en") ?? false) && device != "en"
        let text = english ? Self.englishSample : String(localized: "This is how the voice sounds at this speed.")
        system.onDone = { [weak self] in self?.stop() }
        system.speak(text, voiceId: voice?.identifier, ttsRate: rate)
    }

    func stop() {
        silence()
        AudioSessionOwner.shared.release(.settingsSample)
    }

    private func silence() {
        natural.stop()
        naturalPlaying = false
        system.stop()
    }
}
