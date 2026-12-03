// NowPlaying.swift
// Lock screen and Control Center for Listen mode. Shows the document title (artist: the app name), a progress
// bar worked out from the word position, and the play/pause, previous/next and skip buttons. The system also
// sends the headset and car buttons through here.
//
// Mapping: play / pause / toggle = Listen on or off. Next / previous track = next / previous page.
// Skip forward / back = about 30 seconds of words. Seeking from the lock screen is switched off.
//
// The remote command handlers can be called on any thread, so each one hops to the main queue and then calls
// the handler the reader gave it. Nothing here draws or animates anything.
//
// App-target code (MediaPlayer): written for the iOS 17 SDK, unverified until macOS CI.

import Foundation
import MediaPlayer
import DRCore

@MainActor
final class NowPlayingController {

    struct Handlers {
        var play: @MainActor () -> Void
        var pause: @MainActor () -> Void
        var toggle: @MainActor () -> Void
        var nextPage: @MainActor () -> Void
        var previousPage: @MainActor () -> Void
        /// Seconds, negative = back.
        var skip: @MainActor (Double) -> Void
    }

    private var tokens: [(MPRemoteCommand, Any)] = []
    private var installed = false

    /// Starts listening to the lock screen and headset buttons. Safe to call twice.
    func install(_ handlers: Handlers) {
        guard !installed else { return }
        installed = true
        let center = MPRemoteCommandCenter.shared()

        add(center.playCommand) { handlers.play() }
        add(center.pauseCommand) { handlers.pause() }
        add(center.togglePlayPauseCommand) { handlers.toggle() }
        add(center.nextTrackCommand) { handlers.nextPage() }
        add(center.previousTrackCommand) { handlers.previousPage() }

        center.skipForwardCommand.preferredIntervals = [NSNumber(value: 30)]
        center.skipBackwardCommand.preferredIntervals = [NSNumber(value: 30)]
        addSkip(center.skipForwardCommand, sign: 1, handlers.skip)
        addSkip(center.skipBackwardCommand, sign: -1, handlers.skip)

        // Not supported: the text has no real timeline, so a scrub bar would only mislead.
        center.changePlaybackPositionCommand.isEnabled = false
        center.seekForwardCommand.isEnabled = false
        center.seekBackwardCommand.isEnabled = false
    }

    private func add(_ command: MPRemoteCommand, _ work: @escaping @MainActor () -> Void) {
        command.isEnabled = true
        let token = command.addTarget { _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { work() } }
            return .success
        }
        tokens.append((command, token))
    }

    private func addSkip(_ command: MPSkipIntervalCommand, sign: Double, _ work: @escaping @MainActor (Double) -> Void) {
        command.isEnabled = true
        let token = command.addTarget { event in
            let interval = (event as? MPSkipIntervalCommandEvent)?.interval ?? 30
            DispatchQueue.main.async { MainActor.assumeIsolated { work(sign * interval) } }
            return .success
        }
        tokens.append((command, token))
    }

    /// Updates what the lock screen shows. Call when listening starts or stops and when the page changes.
    func update(title: String, word: Int, totalWords: Int, playing: Bool, speed: Double) {
        guard installed else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyArtist: Brand.appName,
            MPMediaItemPropertyPlaybackDuration: ListenProgress.duration(totalWords: totalWords),
            MPNowPlayingInfoPropertyElapsedPlaybackTime: ListenProgress.elapsed(word: word, totalWords: totalWords),
            MPNowPlayingInfoPropertyPlaybackRate: ListenProgress.playbackRate(playing: playing, speed: speed),
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0
        ]
        info[MPNowPlayingInfoPropertyMediaType] = NSNumber(value: MPNowPlayingInfoMediaType.audio.rawValue)
        let center = MPNowPlayingInfoCenter.default()
        center.nowPlayingInfo = info
        center.playbackState = playing ? .playing : .paused
    }

    /// The reader was closed: take the buttons back and empty the lock screen.
    func remove() {
        for (command, token) in tokens {
            command.removeTarget(token)
            command.isEnabled = false
        }
        tokens = []
        installed = false
        let center = MPNowPlayingInfoCenter.default()
        center.nowPlayingInfo = nil
        center.playbackState = .stopped
    }
}
