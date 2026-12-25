import AVFoundation
import DRCore

/// Reads a page with the natural voice, a few sentences at a time. The next piece is made while this one plays.
/// The highlighted word is estimated from the length of each piece, so it can drift a little inside a piece.
@MainActor
final class NaturalSpeaker {
    var onWord: (@MainActor (Int) -> Void)?
    var onFinish: (@MainActor () -> Void)?
    var onInterrupted: (@MainActor () -> Void)?

    private var task: Task<Void, Never>?
    private var player: AVAudioPlayer?
    private var interruption: NSObjectProtocol?

    func start(words: [String], language: String, style: String, rate: Double) {
        stop()
        interruption = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            let began = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt)
                == AVAudioSession.InterruptionType.began.rawValue
            guard began else { return }
            MainActor.assumeIsolated {
                guard let self, self.task != nil else { return }
                self.stop()
                self.onInterrupted?()
            }
        }
        task = Task { [weak self] in
            do {
                try await self?.speak(words: words, language: language, style: style, rate: rate)
                guard !Task.isCancelled else { return }
                self?.stop()
                self?.onFinish?()
            } catch {
                guard !Task.isCancelled else { return }
                self?.stop()
                self?.onInterrupted?()
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        player?.stop()
        player = nil
        if let interruption { NotificationCenter.default.removeObserver(interruption) }
        interruption = nil
    }

    private func speak(words: [String], language: String, style: String, rate: Double) async throws {
        let pieces = NaturalVoiceText.pieces(of: words)
        func make(_ range: Range<Int>) -> Task<NaturalVoiceEngine.Audio, Error> {
            let text = Segmentation.spoken(Array(words[range]))
            return Task.detached(priority: .userInitiated) {
                try await NaturalVoiceEngine.shared().synthesize(text, language: language, style: style, speed: rate)
            }
        }
        var next = pieces.isEmpty ? nil : make(pieces[0])
        defer { next?.cancel() }
        for (index, range) in pieces.enumerated() {
            guard let making = next else { return }
            let audio = try await making.value
            try Task.checkCancellation()
            next = index + 1 < pieces.count ? make(pieces[index + 1]) : nil

            let player = try AVAudioPlayer(data: audio.wav)
            self.player = player
            guard player.play() else { throw CocoaError(.featureUnsupported) }
            let starts = NaturalVoiceText.wordStarts(words: Array(words[range]), seconds: audio.seconds)
            var spoken = -1
            while player.isPlaying {
                let word = (starts.lastIndex { $0 <= player.currentTime }) ?? 0
                if word != spoken {
                    spoken = word
                    onWord?(range.lowerBound + word)
                }
                try await Task.sleep(nanoseconds: 50_000_000)
            }
        }
    }
}
