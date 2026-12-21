// WordCard.swift
// The Word card (CONTRACT-R3 section 4): what the reader sees after pressing and holding a word. The word large,
// in the reader's own font at twice the reader's size, cut into syllable-style pieces with a still middle dot, and
// labelled buttons: "Say it again", "Look up" (CONTRACT-R4 section 4: the iPhone's own offline dictionary, shown only
// when it knows the word; DictionaryLookup.swift) and "Close". The word has already been said once by the time the card
// is drawn. No network.
//
// The card lives in the strip above the bottom bar (ListenStripView), opens and closes instantly, and sits on an
// opaque theme surface. It is an overlay: it never changes the page, the ruler or any layout. Colours come from the
// theme only (the drawn theme, so the Comfort filter's tint applies). Nothing here animates.
//
// App-target code: written for the iOS 17 SDK, unverified until macOS CI.

import SwiftUI
import UIKit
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

    private let target: CGFloat = 44

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        // One row when the word and the buttons fit side by side (a long word, or a phone held upright, gives two).
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                word(fixed: true)
                Spacer(minLength: 0)
                buttons
            }
            VStack(alignment: .leading, spacing: 4) {
                word(fixed: false)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        buttons
                        Spacer(minLength: 0)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            sayAgainButton
                            if state.canLookUp { lookUpButton }
                            Spacer(minLength: 0)
                        }
                        closeButton
                    }
                }
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .background(theme.surfaceColor, in: shape)
        .overlay(shape.strokeBorder(theme.borderColor, lineWidth: 1))
        // The whole card takes the touch, so a tap beside the buttons never reaches the page below and turns it.
        .contentShape(shape)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Word card")
    }

    /// The word, large. `fixed` keeps it on one line at full size (so `ViewThatFits` can tell whether it fits next to
    /// the buttons). Otherwise a very long word shrinks, to at most half, rather than wrap or be cut.
    private func word(fixed: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            largeWord(fixed: fixed)
            if let words = state.content.numberWords {
                Text(verbatim: words)
                    .font(ChromeFont.label(.body))
                    .foregroundStyle(theme.textColor)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private func largeWord(fixed: Bool) -> some View {
        let text = Text(verbatim: state.content.display)
            .font(Self.wordFont(look))
            .kerning(CGFloat(look.letterEm) * look.wordSize)
            .foregroundStyle(theme.textColor)
            .lineLimit(1)
        if fixed {
            text
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityLabel(Text(verbatim: state.content.spoken))
        } else {
            text
                .minimumScaleFactor(0.5)
                .accessibilityLabel(Text(verbatim: state.content.spoken))
        }
    }

    @ViewBuilder
    private var buttons: some View {
        sayAgainButton
        if state.canLookUp {
            lookUpButton
        }
        closeButton
    }

    private var sayAgainButton: some View {
        Button(action: onSayAgain) {
            Text("Say it again")
                .font(ChromeFont.label(.footnote, bold: true))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 14)
                .frame(minHeight: target)
                .background(theme.accentColor, in: Capsule())
        }
        .buttonStyle(ReaderControlStyle(theme: theme, tint: theme.accentTextColor))
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel("Say the word again")
    }

    private var lookUpButton: some View {
        Button(action: onLookUp) {
            Text("Look up")
                .font(ChromeFont.label(.footnote, bold: true))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 12)
                .frame(minHeight: target)
                .overlay(Capsule().strokeBorder(theme.borderColor, lineWidth: 1))
        }
        .buttonStyle(ReaderControlStyle(theme: theme))
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel("Look up the word in the dictionary")
    }

    private var closeButton: some View {
        Button(action: onClose) {
            Text("Close")
                .font(ChromeFont.label(.footnote))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 12)
                .frame(minHeight: target)
        }
        .buttonStyle(ReaderControlStyle(theme: theme))
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel("Close the word card")
    }

    /// The reader's font at the card's size. A fixed size, not Dynamic Type: this is reading text, like the page.
    /// The system font when the bundled face is not installed.
    static func wordFont(_ look: WordCardLook) -> Font {
        let size = look.wordSize
        if let name = ReaderFont.byId(look.fontId).regular, UIFont(name: name, size: size) != nil {
            return Font.custom(name, fixedSize: size)
        }
        return Font.system(size: size)
    }
}
