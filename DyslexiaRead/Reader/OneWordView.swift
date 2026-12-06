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

    private let blocks: [Block]
    private let totalWords: Int
    private let wpm: Int
    @ObservationIgnored private var task: Task<Void, Never>?
    /// Seconds of words shown since the last pause.
    @ObservationIgnored private var shownSincePause: TimeInterval = 0
    /// Block start indices, for a quick word lookup.
    private let blockStarts: [Int]

    init(blocks: [Block], totalWords: Int, start: Int, wpm: Int) {
        self.blocks = blocks
        self.totalWords = totalWords
        self.wpm = min(max(wpm, RSVPPlan.wpmRange.lowerBound), RSVPPlan.wpmRange.upperBound)
        self.blockStarts = blocks.map { $0.start }
        self.index = totalWords > 0 ? min(max(0, start), totalWords - 1) : 0
        self.word = token(at: index)
    }

    /// True when the last word is on show.
    var atEnd: Bool { index >= totalWords - 1 }

    func play() {
        guard !isPlaying, !needsPause, totalWords > 0 else { return }
        if atEnd { return }
        isPlaying = true
        schedule()
    }

    func pause() {
        isPlaying = false
        task?.cancel()
        task = nil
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
        let lo = max(0, index - 4 * ResumeRecap.maxWords)
        let hi = min(totalWords, index + 1)
        guard lo < hi else { return }
        let sentences = TextModel.sentenceRanges(blocks, overlapping: lo..<hi)
        let target = RSVPPlan.backSentenceIndex(from: index, sentences: sentences)
        let wasPlaying = isPlaying
        pause()
        show(target)
        if wasPlaying { play() }
    }

    private func show(_ i: Int) {
        guard totalWords > 0 else { return }
        index = min(max(0, i), totalWords - 1)
        word = token(at: index)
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
                    return
                }
                self.show(self.index + 1)
                if RSVPPlan.pausePromptDue(secondsSinceLastPause: self.shownSincePause) {
                    self.isPlaying = false
                    self.needsPause = true
                    return
                }
            }
        }
    }

    private func token(at global: Int) -> String {
        guard !blocks.isEmpty else { return "" }
        let b = PageMath.pageIndex(containing: global, firstWords: blockStarts)
        guard blocks.indices.contains(b) else { return "" }
        let block = blocks[b]
        let local = global - block.start
        return block.words.indices.contains(local) ? block.words[local] : ""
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
                .font(Self.wordFont(fontId: fontId, size: wordSize))
                .kerning(CGFloat(letterEm) * wordSize)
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

    /// The reader's font at a fixed size (reading text, not Dynamic Type). The system font when the file is missing.
    static func wordFont(fontId: String, size: CGFloat) -> Font {
        if let name = ReaderFont.byId(fontId).regular, UIFont(name: name, size: size) != nil {
            return Font.custom(name, fixedSize: size)
        }
        return Font.system(size: size)
    }
}
