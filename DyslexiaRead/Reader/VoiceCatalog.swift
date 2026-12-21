// VoiceCatalog.swift
// Which voices are installed, which one the reader speaks with, and Personal Voice access (CONTRACT-R3 section 5).
//
// The reader (Speaker.swift and WordSpeaker.swift) and Settings can both use it. The decisions themselves live in
// `ReaderVoice` (ReaderLogic.swift: Foundation only, tested on Linux). This file only reads the installed voices
// from AVFoundation, hands them to that logic and maps the answer back.
//
// Order of preference when the reader picks a voice by itself: premium, then enhanced, then default quality; at one
// level an ordinary voice before an old "Eloquence" one, then a voice from the device's region, then the voice the
// system itself would use. The voice chosen in Settings (`ReaderSettings.voiceId`) wins when it is installed and
// speaks the document's language. The language is the document's, else the device's, else English.
// Joke (novelty) voices and personal voices are never picked by themselves, and joke voices are left out of lists.
//
// Personal Voice is the person's own voice, recorded on this phone in iOS Settings > Accessibility > Personal Voice.
// It stays on the phone. It needs the person's permission, asked on demand with `requestAuthorization` (never at
// launch), and `NSPersonalVoiceUsageDescription` in the Info.plist (project.yml, owned by the lead). Personal voices
// only appear in the system's list once the permission is `.authorized`. No network voices, no cloning of anyone.
//
// Public-in-module API used by Settings:
//   VoiceCatalog.authorizationStatus                      the system's answer now
//   VoiceCatalog.requestAuthorization(completion:)        asks once; completion runs on the main actor
//   VoiceCatalog.voices(for:)                             voices for a language, own voices first, then best first
//   VoiceCatalog.personalVoices()                         the person's own voices (empty until authorised)
//   VoiceCatalog.isPersonal(_:)                           true for one of the person's own voices
//   VoiceCatalog.isPersonalVoice(id:)                     the same, by identifier
//   VoiceCatalog.voice(languageCode:preferredId:)         the voice the reader speaks with
//
// App-target code (AVFoundation): written for the iOS 17 SDK, unverified until macOS CI.

import AVFoundation
import DRCore

enum VoiceCatalog {

    // MARK: Personal Voice

    /// What the system says about Personal Voice access now (`.notDetermined` until the person has been asked).
    static var authorizationStatus: AVSpeechSynthesizer.PersonalVoiceAuthorizationStatus {
        AVSpeechSynthesizer.personalVoiceAuthorizationStatus
    }

    /// Shows the system permission question once. `completion` runs on the main actor with the answer. A person who
    /// already answered gets the same answer straight back, without a second question.
    static func requestAuthorization(
        completion: @escaping @MainActor (AVSpeechSynthesizer.PersonalVoiceAuthorizationStatus) -> Void
    ) {
        AVSpeechSynthesizer.requestPersonalVoiceAuthorization { status in
            Task { @MainActor in completion(status) }
        }
    }

    /// True when `voice` is one of the person's own recorded voices.
    static func isPersonal(_ voice: AVSpeechSynthesisVoice) -> Bool {
        voice.voiceTraits.contains(.isPersonalVoice)
    }

    /// True when the voice with this identifier is installed and is one of the person's own recorded voices. The reader
    /// uses it to leave a Personal Voice chosen earlier unused while Lagom Plus is not unlocked (CONTRACT-R4 section 6).
    static func isPersonalVoice(id: String?) -> Bool {
        guard let id, !id.isEmpty, let voice = AVSpeechSynthesisVoice(identifier: id) else { return false }
        return isPersonal(voice)
    }

    /// True for the joke voices (Bubbles, Zarvox ...).
    static func isNovelty(_ voice: AVSpeechSynthesisVoice) -> Bool {
        voice.voiceTraits.contains(.isNoveltyVoice)
    }

    /// The person's own voices. Empty until Personal Voice is allowed (and while none is recorded).
    static func personalVoices() -> [AVSpeechSynthesisVoice] {
        guard authorizationStatus == .authorized else { return [] }
        return AVSpeechSynthesisVoice.speechVoices().filter { isPersonal($0) }
    }

    // MARK: Lists

    /// The voices that speak `language` (a BCP 47 tag such as "en", "fr" or "pt-BR"; nil is the device language),
    /// the person's own voices first, then premium, enhanced and default voices, best first. When no voice speaks
    /// `language`, the device language's voices are returned instead, then English. Joke voices are left out.
    static func voices(for language: String?) -> [AVSpeechSynthesisVoice] {
        let all = AVSpeechSynthesisVoice.speechVoices()
        var byId: [String: AVSpeechSynthesisVoice] = [:]
        for voice in all where byId[voice.identifier] == nil { byId[voice.identifier] = voice }
        let ordered = ReaderVoice.listing(
            all.map(candidate), language: language,
            deviceLanguage: deviceLanguage, deviceRegion: deviceRegion,
            systemDefaultIds: systemDefaultIds(for: language))
        return ordered.compactMap { byId[$0.id] }
    }

    /// True when every installed voice for `language` is of the basic quality, so read-aloud will sound flat.
    static func hasOnlyBasicVoices(for language: String?) -> Bool {
        let own = voices(for: language).filter { !isPersonal($0) }
        return !own.isEmpty && own.allSatisfy { $0.quality == .default }
    }

    // MARK: The voice the reader speaks with

    /// The voice for a text in `languageCode` ("en", "de" ... nil when unknown). `preferredId` is the voice chosen in
    /// Settings. nil means "use the system default", which `AVSpeechUtterance` does for a nil voice.
    static func voice(languageCode: String?, preferredId: String?) -> AVSpeechSynthesisVoice? {
        var chosen: AVSpeechSynthesisVoice?
        if let id = preferredId, !id.isEmpty { chosen = AVSpeechSynthesisVoice(identifier: id) }
        let all = AVSpeechSynthesisVoice.speechVoices()
        let id = ReaderVoice.pick(
            preferred: chosen.map(candidate), candidates: all.map(candidate),
            documentLanguage: languageCode,
            deviceLanguage: deviceLanguage, deviceRegion: deviceRegion,
            systemDefaultIds: systemDefaultIds(for: languageCode))
        guard let id else { return nil }
        if let chosen, chosen.identifier == id { return chosen }
        return all.first { $0.identifier == id } ?? AVSpeechSynthesisVoice(identifier: id)
    }

    // MARK: Helpers

    private static var deviceLanguage: String {
        Locale.current.language.languageCode?.identifier ?? "en"
    }

    private static var deviceRegion: String? {
        Locale.current.region?.identifier
    }

    private static func candidate(_ voice: AVSpeechSynthesisVoice) -> ReaderVoice.Candidate {
        ReaderVoice.Candidate(id: voice.identifier, language: voice.language, quality: voice.quality.rawValue,
                              isPersonal: isPersonal(voice), isNovelty: isNovelty(voice))
    }

    /// The voices the system itself would use for the language (with and without the device's region): the tie
    /// break between ordinary voices of one quality.
    private static func systemDefaultIds(for language: String?) -> Set<String> {
        let primary: String
        if let language, !ReaderVoice.primaryLanguage(language).isEmpty {
            primary = ReaderVoice.primaryLanguage(language)
        } else {
            primary = deviceLanguage
        }
        var ids = Set<String>()
        if let region = deviceRegion, let voice = AVSpeechSynthesisVoice(language: primary + "-" + region) {
            ids.insert(voice.identifier)
        }
        if let voice = AVSpeechSynthesisVoice(language: primary) {
            ids.insert(voice.identifier)
        }
        return ids
    }
}
