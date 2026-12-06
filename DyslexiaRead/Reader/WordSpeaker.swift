// WordSpeaker.swift
// Says one word for the Word card (CONTRACT-R3 section 4), with the voice and speed the reader listens with.
// It owns its own AVSpeechSynthesizer, apart from the page `Speaker`, so saying a word never touches the page
// utterance, its highlight or the lock screen. The view model stops page listening first (and keeps its place).
//
// Audio session: .playback with mode .spokenAudio, activated here when a word starts (the page Speaker gives the
// session back when it shuts down, so this one cannot rely on it being active). `shutdown()` gives it back so
// other apps' audio can carry on.
//
// Callbacks from a word that was stopped or replaced are ignored (compared by identity).
//
// App-target code (AVFoundation): written for the iOS 17 SDK, unverified until macOS CI.

import AVFoundation
import DRCore

@MainActor
final class WordSpeaker {

    /// The word was said to its end. Not called when it was stopped, replaced or cancelled by the system.
    var onFinish: (@MainActor () -> Void)?

    private let synthesizer = AVSpeechSynthesizer()
    private let bridge = WordSpeakerBridge()
    private var current: AVSpeechUtterance?

    init() {
        bridge.owner = self
        synthesizer.delegate = bridge
    }

    /// True from the moment a word is handed to the voice until it ends or is stopped.
    var isSpeaking: Bool { current != nil }

    /// Says `word` once, replacing anything this speaker is saying.
    /// - Parameters:
    ///   - rate: Settings speed, 0.7...2.0 (1.0 is the normal voice speed), already limited to the free range without Plus.
    ///   - voiceId: `AVSpeechSynthesisVoice.identifier` chosen in Settings, if any.
    ///   - languageCode: primary language of the document ("en", "de"), if known.
    func speak(_ word: String, rate: Double, voiceId: String?, languageCode: String?) {
        stop()
        guard !word.isEmpty else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [])
        try? session.setActive(true)
        let utterance = AVSpeechUtterance(string: word)
        utterance.rate = SpeechPlan.avRate(for: rate)
        utterance.voice = VoiceCatalog.voice(languageCode: languageCode, preferredId: voiceId)
        current = utterance
        synthesizer.speak(utterance)
    }

    /// Stops at once. A late callback from the stopped word is ignored.
    func stop() {
        let hadWord = current != nil
        current = nil
        if hadWord, synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }

    /// Stop, and give the audio session back so other apps' audio can resume.
    func shutdown() {
        stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: Events (called by the bridge on the main thread)

    fileprivate func didFinish(_ id: ObjectIdentifier) {
        guard let current, ObjectIdentifier(current) == id else { return }
        self.current = nil
        onFinish?()
    }

    fileprivate func didCancel(_ id: ObjectIdentifier) {
        guard let current, ObjectIdentifier(current) == id else { return }
        self.current = nil
    }
}

// MARK: - Delegate bridge

/// AVSpeechSynthesizer holds its delegate weakly, so the WordSpeaker keeps this object. Events are handed to the
/// main actor in the order they arrive.
private final class WordSpeakerBridge: NSObject, AVSpeechSynthesizerDelegate {
    weak var owner: WordSpeaker?

    private func onMain(_ work: @escaping @MainActor (WordSpeaker) -> Void) {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                if let speaker = owner { work(speaker) }
            }
        } else {
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    if let speaker = self?.owner { work(speaker) }
                }
            }
        }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        onMain { $0.didFinish(id) }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        onMain { $0.didCancel(id) }
    }
}
