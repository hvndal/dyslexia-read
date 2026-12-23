import AVFoundation

/// The only code that touches the audio session. Whoever makes sound claims it and releases it afterwards; it goes back to
/// other apps when the last claim ends. Before this, one word spoken aloud would have ended a study sound.
@MainActor
final class AudioSessionOwner {
    enum Claim: Hashable { case pageVoice, wordVoice, settingsSample, studySound }

    static let shared = AudioSessionOwner()

    private(set) var claims: Set<Claim> = []

    /// Call before every start, also when the claim is held already: after a phone call the session is inactive.
    func claim(_ claim: Claim) {
        claims.insert(claim)
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [])
        try? session.setActive(true)
    }

    /// Stop the sound first. Does nothing for a claim that is not held, so a screen that never played anything cannot end
    /// the sound of another one.
    func release(_ claim: Claim) {
        guard claims.remove(claim) != nil, claims.isEmpty else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
