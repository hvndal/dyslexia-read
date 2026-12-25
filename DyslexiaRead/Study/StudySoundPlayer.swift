import AVFoundation
import DRCore

/// Plays one background sound in a seamless loop, and the soft tone at the end of a session. The sounds are made by
/// `SoundRecipe`; nothing is recorded, downloaded or licensed.
@MainActor
final class StudySoundPlayer {
    private let engine = AVAudioEngine()
    private let loopNode = AVAudioPlayerNode()
    private let toneNode = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: SoundRecipe.defaultSampleRate, channels: 1)

    /// The sound on now, nil when it is quiet.
    private(set) var playing: StudySound?
    /// The last sound made. One is enough: a loop is about 5 MB.
    private var ready: (sound: StudySound, buffer: AVAudioPCMBuffer)?
    private var volume: Double = StudySettings.defaultVolume
    private var isDucked = false
    private var wanted: StudySound?
    private var fade: Task<Void, Never>?
    private var isWired = false
    /// Tones that have not ended yet. The engine keeps running for them.
    private var tones = 0
    private var watchers: [NSObjectProtocol] = []

    /// Starts `sound`, or changes to it. Making a loop takes a moment, so it happens away from the main thread.
    func play(_ sound: StudySound, volume: Double) async {
        self.volume = volume
        wanted = sound
        // After an interruption the engine may stand still although a sound is chosen: then start it again.
        if playing == sound && engine.isRunning {
            applyVolume(over: 0.3)
            return
        }
        let buffer: AVAudioPCMBuffer?
        if let ready, ready.sound == sound {
            buffer = ready.buffer
        } else {
            let samples = await Task.detached(priority: .userInitiated) { SoundRecipe.loop(sound) }.value
            buffer = makeBuffer(samples)
        }
        // Another choice, or silence, may have come in the meantime.
        guard wanted == sound, let buffer else { return }
        ready = (sound, buffer)
        guard start() else { return }
        loopNode.stop()
        loopNode.volume = 0
        loopNode.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
        loopNode.play()
        playing = sound
        applyVolume(over: 1.2)
    }

    func setVolume(_ volume: Double) {
        self.volume = volume
        applyVolume(over: 0.2)
    }

    /// Quieter while a voice reads aloud, so every word is easy to hear.
    func duck(_ on: Bool) {
        guard isDucked != on else { return }
        isDucked = on
        applyVolume(over: 0.6)
    }

    func stop() {
        wanted = nil
        fade?.cancel()
        guard playing != nil else { return }
        playing = nil
        loopNode.stop()
        endIfSilent()
    }

    /// One soft tone. It never sounds like an alarm.
    func chime() {
        guard let buffer = makeBuffer(SoundRecipe.chime()), start() else { return }
        toneNode.volume = Float(max(0.35, volume))
        toneNode.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
        toneNode.play()
        tones += 1
        // Give the audio session back once the tone has ended, unless a sound goes on.
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard let self else { return }
            self.tones -= 1
            self.endIfSilent()
        }
    }

    // MARK: Engine

    private func start() -> Bool {
        AudioSessionOwner.shared.claim(.studySound)
        if !isWired {
            isWired = true
            engine.attach(loopNode)
            engine.attach(toneNode)
            engine.connect(loopNode, to: engine.mainMixerNode, format: format)
            engine.connect(toneNode, to: engine.mainMixerNode, format: format)
            watch()
        }
        if engine.isRunning { return true }
        do {
            try engine.start()
            return true
        } catch {
            AudioSessionOwner.shared.release(.studySound)
            return false
        }
    }

    private func endIfSilent() {
        guard playing == nil, wanted == nil, tones == 0 else { return }
        toneNode.stop()
        engine.stop()
        AudioSessionOwner.shared.release(.studySound)
    }

    /// After a phone call, or when another loudspeaker is chosen, the engine has stopped: start the same sound again. When the
    /// headphones are pulled out the sound stops, so it never fills a quiet room. A tap on its tile starts it again.
    private func watch() {
        let center = NotificationCenter.default
        watchers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.restart() }
        })
        watchers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let ended = raw.flatMap(AVAudioSession.InterruptionType.init(rawValue:)) == .ended
            let options = (note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt).map(AVAudioSession.InterruptionOptions.init(rawValue:))
            guard ended, options?.contains(.shouldResume) == true else { return }
            MainActor.assumeIsolated { self?.restart() }
        })
        watchers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            let reason = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? NSNumber)?.uintValue ?? 99
            guard ListenInterruption.shouldPauseOnRouteChange(reasonRaw: reason) else { return }
            MainActor.assumeIsolated {
                self?.stop()
                self?.loopNode.stop()
            }
        })
    }

    private func restart() {
        guard let sound = playing ?? wanted else { return }
        playing = nil
        let volume = self.volume
        Task {
            // The headphones may have been pulled out in the meantime.
            guard wanted == sound else { return }
            await play(sound, volume: volume)
        }
    }

    private func makeBuffer(_ samples: [Float]) -> AVAudioPCMBuffer? {
        guard let format, !samples.isEmpty,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0] else { return nil }
        samples.withUnsafeBufferPointer { source in
            guard let base = source.baseAddress else { return }
            channel.update(from: base, count: samples.count)
        }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        return buffer
    }

    /// Volume changes in small steps, so nothing jumps in the ears. Loudness is heard in proportion, so the setting is squared.
    private func applyVolume(over seconds: Double) {
        fade?.cancel()
        let from = loopNode.volume
        let goal = Float(volume * volume * (isDucked ? 0.35 : 1))
        let steps = max(1, Int(seconds / 0.04))
        fade = Task { [weak self] in
            for step in 1...steps {
                try? await Task.sleep(nanoseconds: 40_000_000)
                guard !Task.isCancelled, let self else { return }
                self.loopNode.volume = from + (goal - from) * Float(step) / Float(steps)
            }
        }
    }
}
