// OneWordView.swift
// Labs: One word at a time (CONTRACT-R4 section 5; Moussaoui 2025). Opt-in, default off, part of Lagom Plus, and off
// while the Comfort filter is on. The page is hidden and the text is shown as ONE centred word at a time, at the speed
// chosen in Settings (180-280 words a minute, default 220), with a longer hold after commas (+150 ms) and sentence ends
// (+300 ms) (DRCore `RSVPPlan`). The only change on screen is the word itself being swapped: no fade, no slide, no
// flashing marks, no progress animation. Buttons only (nothing follows a finger): "Back sentence", "Pause"/"Play" and
// "Back to page". After 10 minutes of words it stops by itself and asks for a pause ("Take a short pause"), and only
// carries on when the person taps "Continue".
//
// The label in Settings says no study shows this helps for everyone; this screen makes no claims.
//
// App-target code: written for the iOS 17 SDK, unverified until macOS CI.

import SwiftUI
import UIKit
import Observation
import DRCore

/// Drives One word at a time: which word is on show, the timer that swaps it, and the pause prompt.
@MainActor
@Observable
final class OneWordPlayer {
    /// Global index of the word on show.
    private(set) var index: Int
    /// The word on show, as `TextModel` made it (punctuation and all).
    private(set) var word: String = ""
    private(set) var isPlaying = false
    /// The mandatory pause prompt is on show (after `RSVPPlan.pausePromptInterval` of words).
    private(set) var needsPause = false

    /// Called whenever the words stop, so the place is kept.
    @ObservationIgnored var onPause: (@MainActor () -> Void)?

    private let text: ReadingText
    private let wpm: Int
    @ObservationIgnored private var task: Task<Void, Never>?
    /// Seconds of words shown since the last pause.
    @ObservationIgnored private var shownSincePause: TimeInterval = 0

    init(text: ReadingText, start: Int, wpm: Int) {
        self.text = text
        self.wpm = min(max(wpm, RSVPPlan.wpmRange.lowerBound), RSVPPlan.wpmRange.upperBound)
        self.index = 0
        show(start)
    }

    /// True when the last word is on show.
    var atEnd: Bool { PictureText.readable(from: index + 1, forward: true, in: text) == nil }

    func play() {
        guard !isPlaying, !needsPause, text.total > 0 else { return }
        if atEnd { return }
        isPlaying = true
        schedule()
    }

    func pause() {
        isPlaying = false
        task?.cancel()
        task = nil
        onPause?()
    }

    func togglePlay() {
        if isPlaying { pause() } else { play() }
    }

    func stop() {
        pause()
    }

    /// "Continue" on the pause prompt.
    func continueAfterPause() {
        needsPause = false
        shownSincePause = 0
        play()
    }

    /// "Back sentence": the start of this sentence, or of the one before when already at its start
    /// (`RSVPPlan.backSentenceIndex`). Keeps playing if it was playing.
    func backSentence() {
        guard let sentence = text.sentence(at: index) else { return }
        // The sentence before, past any picture between the two.
        let before = PictureText.readable(from: sentence.lowerBound - 1, forward: false, in: text).flatMap { text.sentence(at: $0) }
        let target = RSVPPlan.backSentenceIndex(from: index, sentences: [before, sentence].compactMap { $0 })
        let wasPlaying = isPlaying
        pause()
        show(target)
        if wasPlaying { play() }
    }

    /// Shows the word at `i`, or the next one that is not a picture.
    private func show(_ i: Int) {
        let i = min(max(0, i), max(0, text.total - 1))
        guard let at = PictureText.readable(from: i, forward: true, in: text)
                ?? PictureText.readable(from: i, forward: false, in: text) else { return }
        index = at
        word = PictureText.run(at..<(at + 1), in: text)?.text ?? ""
    }

    /// Waits for the word on show, then shows the next, until paused, at the end, or due for a pause.
    private func schedule() {
        task?.cancel()
        task = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let hold = RSVPPlan.durations(words: [self.word], wpm: self.wpm).first ?? 0.27
                try? await Task.sleep(nanoseconds: UInt64(max(0.05, hold) * 1_000_000_000))
                if Task.isCancelled || !self.isPlaying { return }
                self.shownSincePause += hold
                if self.atEnd {
                    self.isPlaying = false
                    self.onPause?()
                    return
                }
                self.show(self.index + 1)
                if RSVPPlan.pausePromptDue(secondsSinceLastPause: self.shownSincePause) {
                    self.isPlaying = false
                    self.onPause?()
                    self.needsPause = true
                    return
                }
            }
        }
    }
}

/// The One word at a time screen: the word, centred, in the reader's font at twice the reader's size (letter heights
/// matched like the page), and three labelled buttons. Theme colours only. Zero motion.
struct OneWordView: View {
    let player: OneWordPlayer
    let theme: Theme
    let fontId: String
    let sizePt: Int
    let letterEm: Double
    let margin: CGFloat
    let glass: Bool
    let onClose: () -> Void

    private let target: CGFloat = 44

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: onClose) {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left")
                            .imageScale(.small)
                            .accessibilityHidden(true)
                        Text("Back to page")
                            .font(ChromeFont.label(.body, bold: true))
                    }
                    .frame(minHeight: target)
                }
                .buttonStyle(ReaderControlStyle(theme: theme, tint: theme.accentColor))
                .keyboardShortcut(.escape, modifiers: [])
                Spacer(minLength: 0)
                Text("One word at a time")
                    .font(ChromeFont.label(.footnote))
                    .foregroundStyle(theme.mutedColor)
            }
            .padding(.horizontal, margin)
            .padding(.vertical, 4)
            Hairline(theme: theme)

            Spacer(minLength: 0)
            Text(verbatim: player.word)
                .font(ReaderFace.fixed(ReaderFont.byId(fontId), size: wordSize))
                .kerning(CGFloat(ReaderFont.byId(fontId).addedLetterEm(letterEm)) * wordSize)
                .foregroundStyle(theme.textColor)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, margin)
                .accessibilityLabel(Text(verbatim: WordLookup.core(player.word)))
            Spacer(minLength: 0)

            if player.needsPause {
                pausePrompt
                    .padding(.horizontal, margin)
                    .padding(.bottom, 12)
            }
            controls
                .padding(.horizontal, margin)
                .padding(.vertical, 8)
        }
        .background(theme.bgColor.ignoresSafeArea())
    }

    private var wordSize: CGFloat {
        ReaderTypesetter.matchedSize(fontId: fontId, sizePt: sizePt) * 2
    }

    private var controls: some View {
        HStack(spacing: 12) {
            Button(action: { player.backSentence() }) {
                Label { Text("Back sentence") } icon: { Image(systemName: "backward.end") }
                    .font(ChromeFont.label(.body))
                    .padding(.horizontal, 14)
                    .frame(minHeight: target)
            }
            .buttonStyle(ReaderControlStyle(theme: theme))
            .disabled(player.needsPause)
            .accessibilityLabel("Back to the start of the sentence")

            Spacer(minLength: 0)

            Button(action: { player.togglePlay() }) {
                ZStack {
                    playLabel(playing: player.isPlaying)
                    playLabel(playing: !player.isPlaying).hidden()
                }
                .padding(.horizontal, 18)
                .frame(minHeight: target)
                .background(theme.accentColor, in: Capsule())
            }
            .buttonStyle(ReaderControlStyle(theme: theme, tint: theme.accentTextColor))
            .keyboardShortcut(.space, modifiers: [])
            .disabled(player.needsPause || (player.atEnd && !player.isPlaying))
            .accessibilityLabel(player.isPlaying ? Text("Pause") : Text("Play"))
        }
    }

    private func playLabel(playing: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: playing ? "pause" : "play")
                .accessibilityHidden(true)
            (playing ? Text("Pause") : Text("Play"))
                .font(ChromeFont.label(.body, bold: true))
        }
    }

    private var pausePrompt: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return VStack(alignment: .leading, spacing: 8) {
            Text("Take a short pause. Look away from the screen for a moment.")
                .font(ChromeFont.label(.footnote))
                .foregroundStyle(theme.textColor)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: { player.continueAfterPause() }) {
                Text("Continue")
                    .font(ChromeFont.label(.footnote, bold: true))
                    .padding(.horizontal, 14)
                    .frame(minHeight: target)
                    .background(theme.accentColor, in: Capsule())
            }
            .buttonStyle(ReaderControlStyle(theme: theme, tint: theme.accentTextColor))
            .accessibilityLabel("Continue one word at a time")
        }
        .padding(14)
        .frame(maxWidth: 560, alignment: .leading)
        .background(theme.surfaceColor, in: shape)
        .overlay(shape.strokeBorder(theme.borderColor, lineWidth: 1))
        .accessibilityElement(children: .contain)
    }
}
