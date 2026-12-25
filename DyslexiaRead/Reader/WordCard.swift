// WordCard.swift
// The Word card: what the reader sees after pressing and holding a word. The word large, in the reader's own font at
// twice the reader's size, cut into syllable-style pieces with a still middle dot, and labelled buttons: "Say it again",
// "Look up" (the iPhone's own offline dictionary, shown only when it knows the word; DictionaryLookup.swift),
// "Listen from this line" and "Close". The word has already been said once by the time the card is drawn. No network.
//
// The card grows upward from the strip above the bottom bar (`ReaderStrip`), opens and closes at once, and is an
// overlay: it never changes the page, the ruler or any layout. Colours come from the drawn theme only, so the Comfort
// filter's tint applies.
//
// App-target code: written for the iOS 17 SDK.

import SwiftUI
import DRCore

/// The word on the card: its place on the page (global word index) and what to show and say.
struct WordCardState: Equatable {
    var word: Int
    var content: WordCardContent
    /// An installed dictionary has an entry for the word, so "Look up" is offered. Checked once, when the card opens.
    var canLookUp: Bool = false
}

/// How the card draws the word: the reader's font and letter spacing, at twice the reader's size.
struct WordCardLook: Equatable {
    var fontId: String
    var sizePt: Int
    var letterEm: Double

    /// Twice the reader's text size, with the font's letter height matched like the page's (CONTRACT-R4 section 1).
    var wordSize: CGFloat { ReaderTypesetter.matchedSize(fontId: fontId, sizePt: sizePt) * 2 }
}

struct WordCardView: View {
    let theme: Theme
    let state: WordCardState
    let look: WordCardLook
    let onSayAgain: () -> Void
    var onLookUp: () -> Void = {}
    let onClose: () -> Void
    /// nil: the button is not offered.
    var onListenFromLine: (() -> Void)?

    @Environment(\.drAreaStrength) private var strength

    var body: some View {
        let paint = AreaPaint(theme: theme, area: .listen, strength: strength)
        let shape = RoundedRectangle(cornerRadius: 32, style: .continuous)
        VStack(spacing: 12) {
            word

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    sayAgainButton
                    lookUpButton
                }
                VStack(spacing: 10) {
                    sayAgainButton
                    lookUpButton
                }
            }

            if let onListenFromLine {
                AreaButton("Listen from this line", symbol: "headphones", kind: .line, area: .listen,
                           action: onListenFromLine)
            }

            AreaButton("Close", kind: .plain, area: .listen, compact: true, action: onClose)
                .accessibilityLabel(Text("Close the word card"))
        }
        .padding(.horizontal, 18)
        .padding(.top, 16)
        .padding(.bottom, 8)
        .frame(maxWidth: 560)
        // The page colour under the tint, so that no words show through the card.
        .background(shape.fill(paint.tint))
        .background(shape.fill(theme.bgColor))
        .overlay(shape.strokeBorder(theme.borderColor, lineWidth: AppMetrics.outline))
        // The whole card takes the touch, so a tap beside the buttons never reaches the page below and turns it.
        .contentShape(shape)
        .environment(\.drTheme, theme)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Word card"))
        .accessibilityAction(.escape, onClose)
    }

    /// The word, large. A very long word shrinks, to at most half, rather than wrap or be cut.
    private var word: some View {
        VStack(spacing: 2) {
            Text(verbatim: state.content.display)
                .font(Self.wordFont(look))
                .kerning(CGFloat(ReaderFont.byId(look.fontId).addedLetterEm(look.letterEm)) * look.wordSize)
                .foregroundStyle(theme.textColor)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityLabel(Text(verbatim: state.content.spoken))
            if let words = state.content.numberWords {
                Text(verbatim: words)
                    .font(ChromeFont.label(.body))
                    .foregroundStyle(theme.textColor)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var sayAgainButton: some View {
        AreaButton("Say it again", symbol: "speaker.wave.2", area: .listen, action: onSayAgain)
            .accessibilityLabel(Text("Say the word again"))
    }

    @ViewBuilder
    private var lookUpButton: some View {
        if state.canLookUp {
            AreaButton("Look up", symbol: "magnifyingglass", kind: .line, area: .listen, action: onLookUp)
                .accessibilityLabel(Text("Look up the word in the dictionary"))
        }
    }

    /// The reader's font at the card's size. A fixed size, not Dynamic Type: this is reading text, like the page.
    /// The system font when the bundled face is not installed.
    static func wordFont(_ look: WordCardLook) -> Font {
        ReaderFace.fixed(ReaderFont.byId(look.fontId), size: look.wordSize)
    }
}
