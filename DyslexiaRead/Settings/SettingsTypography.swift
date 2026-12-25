import SwiftUI
import UIKit
import DRCore

// Text that looks the way the reader will draw it. Used by the Settings samples and by the calibration
// passages, so what you adjust is what you read.
//
// The attributes and the column width come straight from the reader's own helper, so the two screens can never
// disagree:
//  - `ReaderTypesetter.baseAttributed` (Reader/ReaderTypesetter.swift): font, kerning = letterEm * size, the
//    coupled wider space (Typo.wordSpacingEm), line height multiple, paragraph spacing, left aligned, greedy
//    word wrapping with no hyphens. This file only adds the page's text colour.
//  - `ReaderTypesetter.column(style:cpl:availableWidth:)`: width = cpl * average character width, clamped to the
//    width that is available.
//  - `ReaderTypesetter.metrics(settings:availableWidth:)`: the measured characters per line shown in Settings
//    (the Text page calls it directly).
//
// The page is drawn the way the reader draws it with the comfort filter in play.
//  - Colour: `settings.effectiveTheme` (the tinted and dimmed page when the filter is on, the plain theme when not).
//  - Line height: `SettingsAccent.lineHeight`, which is `settings.effective().lineHeight` raised to the floor the
//    text's language needs for its accents (`AccentSupport.minLineHeight(forLanguage:)`).
// Grain is not drawn here: RootView paints one static grain layer over every screen, the preview included.

/// The column the reader would use on this screen for the current settings.
struct SettingsColumn: Equatable {
    /// Width in points that is actually used (never wider than the space available).
    var width: CGFloat
    /// True when the screen is too narrow for the target.
    var limitedByScreen: Bool
}

enum SettingsText {
    // MARK: Attributed text

    /// `text` set exactly as the reader sets it, in `fontId` (the calibration changes the font and nothing
    /// else), coloured with the ink of the page the reader would draw. `language` is the language of `text`,
    /// which decides how much line height its accents need.
    static func attributed(_ text: String, settings: ReaderSettings, fontId: String, language: String) -> NSAttributedString {
        let out = ReaderTypesetter.baseAttributed(text, style: style(settings, fontId: fontId, language: language))
        out.addAttribute(.foregroundColor, value: settings.effectiveTheme.uiText, range: NSRange(location: 0, length: out.length))
        return out
    }

    // MARK: Measuring

    /// The reader's column for these settings in `fontId`, clamped to `available`.
    static func columnInfo(settings: ReaderSettings, fontId: String, language: String, available: CGFloat) -> SettingsColumn {
        let column = ReaderTypesetter.column(
            style: style(settings, fontId: fontId, language: language),
            cpl: settings.cpl,
            availableWidth: max(available, 120)
        )
        return SettingsColumn(width: max(1, CGFloat(column.width)), limitedByScreen: column.clamped)
    }

    /// Glyph widths and line breaks depend only on font, size and letter spacing; the line height only moves
    /// the lines apart, so the measured column does not change with it.
    private static func style(_ settings: ReaderSettings, fontId: String, language: String) -> ReaderStyle {
        ReaderStyle(
            fontId: fontId,
            sizePt: settings.sizePt,
            letterEm: settings.letterEm,
            lineHeight: SettingsAccent.lineHeight(settings: settings, language: language),
            paragraphSpacing: settings.paragraphSpacing
        )
    }

    /// Size the text needs in a column `width` wide. `maxLines` of 0 means no limit.
    static func layoutSize(_ text: NSAttributedString, width: CGFloat, maxLines: Int) -> CGSize {
        let storage = NSTextStorage(attributedString: text)
        let manager = NSLayoutManager()
        let container = NSTextContainer(size: CGSize(width: width, height: CGFloat.greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        container.maximumNumberOfLines = maxLines
        container.lineBreakMode = maxLines > 0 ? .byTruncatingTail : .byWordWrapping
        manager.addTextContainer(container)
        storage.addLayoutManager(manager)

        var height: CGFloat = 0
        withExtendedLifetime(storage) {
            manager.ensureLayout(for: container)
            height = manager.usedRect(for: container).height
        }
        return CGSize(width: width, height: ceil(height) + 2)
    }
}

extension SettingsText {
    /// The lines `layoutSize` measured, so a reading guide can be drawn on them.
    static func lineBoxes(_ text: NSAttributedString, width: CGFloat, maxLines: Int) -> [LineBox] {
        let storage = NSTextStorage(attributedString: text)
        let manager = NSLayoutManager()
        let container = NSTextContainer(size: CGSize(width: width, height: CGFloat.greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        container.maximumNumberOfLines = maxLines
        container.lineBreakMode = maxLines > 0 ? .byTruncatingTail : .byWordWrapping
        manager.addTextContainer(container)
        storage.addLayoutManager(manager)

        var boxes: [LineBox] = []
        withExtendedLifetime(storage) {
            manager.ensureLayout(for: container)
            manager.enumerateLineFragments(forGlyphRange: manager.glyphRange(for: container)) { rect, _, _, _, _ in
                boxes.append(LineBox(top: Double(rect.minY), height: Double(rect.height), firstWord: 0))
            }
        }
        return boxes
    }
}

/// A non-scrolling, non-editable TextKit 1 text view. No gestures, no animation.
struct SettingsTextRepresentable: UIViewRepresentable {
    let attributed: NSAttributedString
    let maxLines: Int
    let label: String
    /// Language of the text (a BCP 47 code), so VoiceOver reads it in that language.
    let language: String
    /// The size measured by `SettingsText.layoutSize`. The text view never decides its own size, so a
    /// non-scrolling UITextView cannot claim its one-line width and spill out of the column.
    let size: CGSize

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView(usingTextLayoutManager: false)
        view.isEditable = false
        view.isSelectable = false
        view.isScrollEnabled = false
        view.isUserInteractionEnabled = false
        view.backgroundColor = UIColor.clear
        view.textContainerInset = UIEdgeInsets.zero
        view.textContainer.lineFragmentPadding = 0
        view.isAccessibilityElement = true
        view.accessibilityTraits = UIAccessibilityTraits.staticText
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return view
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        size
    }

    func updateUIView(_ view: UITextView, context: Context) {
        view.textContainer.maximumNumberOfLines = maxLines
        view.textContainer.lineBreakMode = maxLines > 0 ? .byTruncatingTail : .byWordWrapping
        view.attributedText = attributed
        view.accessibilityLabel = label
        view.accessibilityLanguage = language
    }
}

/// Text set with the reader's attributes for `fontId`, in a column sized for the current cpl.
struct SettingsSampleText: View {
    let text: String
    let settings: ReaderSettings
    let fontId: String
    /// Language of `text` (a BCP 47 code such as "en" or "fr"), for the accent line-height floor.
    let language: String
    let availableWidth: CGFloat
    /// 0 means show everything.
    let maxLines: Int
    let label: String

    var body: some View {
        let styled = SettingsText.attributed(text, settings: settings, fontId: fontId, language: language)
        let column = SettingsText.columnInfo(settings: settings, fontId: fontId, language: language, available: availableWidth)
        let size = SettingsText.layoutSize(styled, width: column.width, maxLines: maxLines)
        SettingsTextRepresentable(attributed: styled, maxLines: maxLines, label: label, language: language, size: size)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .allowsHitTesting(false)
    }
}
