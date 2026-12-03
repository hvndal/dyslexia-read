import SwiftUI
import UIKit
import DRCore

// Text that looks the way the reader will draw it. Used by the Settings preview and by the calibration
// passages, so what you adjust is what you read.
//
// The attributes and the column width come straight from the reader's own helper, so the two screens can never
// disagree:
//  - `ReaderTypesetter.baseAttributed` (Reader/ReaderTypesetter.swift): font, kerning = letterEm * size, the
//    coupled wider space (Typo.wordSpacingEm), line height multiple, paragraph spacing, left aligned, greedy
//    word wrapping with no hyphens. This file only adds the theme's text colour.
//  - `ReaderTypesetter.column(style:cpl:availableWidth:)`: width = cpl * average character width, clamped to the
//    width that is available.
//  - `ReaderTypesetter.metrics(settings:availableWidth:)`: the measured characters per line shown in Settings
//    (SettingsView calls it directly).
// Symbols relied on: ReaderStyle(_:) with a settable `fontId`, ReaderTypesetter.baseAttributed(_:style:),
// ReaderTypesetter.averageCharWidth(style:), ReaderTypesetter.column(style:cpl:availableWidth:) returning
// PageMath.Column (width, clamped), ReaderTypesetter.metrics(settings:availableWidth:) returning ReaderMetrics
// (measuredCpl, clamped). If the reader renames one, this file and SettingsView are the only places to change.

/// The column the reader would use on this screen for the current settings.
struct SettingsColumn: Equatable {
    /// Width in points that is actually used (never wider than the space available).
    var width: CGFloat
    /// True when the screen is too narrow for the target.
    var limitedByScreen: Bool
}

enum SettingsText {
    /// One complete sentence from Alice's Adventures in Wonderland (public domain) for the preview.
    static let previewSentence =
        "There was nothing so very remarkable in that; nor did Alice think it so very much out of the way to hear the Rabbit say to itself, \u{2018}Oh dear! Oh dear! I shall be late!\u{2019}"

    // MARK: Attributed text

    /// `text` set exactly as the reader sets it, in `fontId` (the calibration changes the font and nothing
    /// else), coloured with the theme's ink.
    static func attributed(_ text: String, settings: ReaderSettings, fontId: String) -> NSAttributedString {
        let out = ReaderTypesetter.baseAttributed(text, style: style(settings, fontId: fontId))
        out.addAttribute(.foregroundColor, value: settings.theme.uiText, range: NSRange(location: 0, length: out.length))
        return out
    }

    // MARK: Measuring

    /// The reader's column for these settings in `fontId`, clamped to `available`.
    static func columnInfo(settings: ReaderSettings, fontId: String, available: CGFloat) -> SettingsColumn {
        let column = ReaderTypesetter.column(
            style: style(settings, fontId: fontId),
            cpl: settings.cpl,
            availableWidth: max(available, 120)
        )
        return SettingsColumn(width: max(1, CGFloat(column.width)), limitedByScreen: column.clamped)
    }

    private static func style(_ settings: ReaderSettings, fontId: String) -> ReaderStyle {
        var style = ReaderStyle(settings)
        style.fontId = fontId
        return style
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

/// A non-scrolling, non-editable TextKit 1 text view. No gestures, no animation.
struct SettingsTextRepresentable: UIViewRepresentable {
    let attributed: NSAttributedString
    let maxLines: Int
    let label: String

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
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        view.textContainer.maximumNumberOfLines = maxLines
        view.textContainer.lineBreakMode = maxLines > 0 ? .byTruncatingTail : .byWordWrapping
        view.attributedText = attributed
        view.accessibilityLabel = label
    }
}

/// Text set with the reader's attributes for `fontId`, in a column sized for the current cpl.
struct SettingsSampleText: View {
    let text: String
    let settings: ReaderSettings
    let fontId: String
    let availableWidth: CGFloat
    /// 0 means show everything.
    let maxLines: Int
    let label: String

    var body: some View {
        let styled = SettingsText.attributed(text, settings: settings, fontId: fontId)
        let column = SettingsText.columnInfo(settings: settings, fontId: fontId, available: availableWidth)
        let size = SettingsText.layoutSize(styled, width: column.width, maxLines: maxLines)
        SettingsTextRepresentable(attributed: styled, maxLines: maxLines, label: label)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .allowsHitTesting(false)
    }
}
