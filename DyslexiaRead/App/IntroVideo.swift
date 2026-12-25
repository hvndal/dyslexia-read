import AVFoundation
import SwiftUI
import UIKit
import DRCore

/// The slow, wordless intro (tools/intro/render.js) with a caption for each 5 second scene. It has no sound, so it
/// never interrupts audio. It is watched from Help. With Reduce Motion on it does not start by itself.
@MainActor
struct IntroVideo: View {
    let theme: Theme

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var player = IntroVideo.makePlayer()
    @State private var scene = 0
    @State private var playing = false
    @State private var observer: Any?

    private static let sceneSeconds = 5.0
    private static let captions: [LocalizedStringKey] = [
        "Crowded pages become calm, roomy ones.",
        "A soft bar keeps your place.",
        "Listen while each word is marked.",
        "Press and hold a word or a number for help.",
        "A soft dark page when light is too much.",
    ]

    private static func makePlayer() -> AVPlayer? {
        guard let url = Bundle.main.url(forResource: "intro", withExtension: "mp4") else { return nil }
        let player = AVPlayer(url: url)
        player.isMuted = true
        player.allowsExternalPlayback = false
        player.preventsDisplaySleepDuringVideoPlayback = false
        return player
    }

    var body: some View {
        if let player {
            VStack(alignment: .leading, spacing: 12) {
                PlayerSurface(player: player)
                    .aspectRatio(0.8, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(theme.borderColor, lineWidth: 1))
                    .frame(maxWidth: .infinity, maxHeight: 360)
                    .accessibilityHidden(true)

                Text(Self.captions[scene])
                    .font(ChromeFont.label(.body))
                    .foregroundStyle(theme.textColor)
                    .fixedSize(horizontal: false, vertical: true)

                Button(action: toggle) {
                    if playing {
                        Text("Pause video")
                    } else {
                        Text("Play video")
                    }
                }
                .buttonStyle(AreaButtonStyle(kind: .plain, fillsWidth: false))
            }
            .onAppear(perform: start)
            .onDisappear(perform: stop)
        }
    }

    private func start() {
        guard let player else { return }
        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        observer = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { time in
            MainActor.assumeIsolated {
                let now = time.seconds
                guard now.isFinite else { return }
                scene = min(Self.captions.count - 1, max(0, Int(now / Self.sceneSeconds)))
                playing = player.timeControlStatus != .paused
            }
        }
        if !reduceMotion {
            player.play()
            playing = true
        }
    }

    private func stop() {
        player?.pause()
        if let observer { player?.removeTimeObserver(observer) }
        observer = nil
        playing = false
    }

    private func toggle() {
        guard let player else { return }
        if playing {
            player.pause()
        } else {
            if let end = player.currentItem?.duration.seconds, end.isFinite, player.currentTime().seconds >= end - 0.1 {
                player.seek(to: .zero)
            }
            player.play()
        }
        playing.toggle()
    }
}

/// A bare video layer: no system controls, which would fade and slide.
private struct PlayerSurface: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> Surface {
        let view = Surface()
        view.isUserInteractionEnabled = false
        view.layerForPlayer.player = player
        view.layerForPlayer.videoGravity = .resizeAspect
        return view
    }

    func updateUIView(_ view: Surface, context: Context) {}

    final class Surface: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var layerForPlayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}
