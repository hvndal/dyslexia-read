import SwiftUI
import UIKit
import DRCore

/// A few lines set as the reader would set them now: page colour, font, size, spacing, reading guide, margin
/// guide and the Comfort filter. The dimmer and grain lie over the whole app, so this sample has them already.
@MainActor
struct SettingsLivePreview: View {
    let width: CGFloat
    let maxLines: Int

    @Environment(AppModel.self) private var model

    private static let inset: CGFloat = 16
    /// Same distance from the text as in the reader.
    private static let guideGap: CGFloat = 12

    var body: some View {
        let settings = model.settings
        let drawn = settings.effective()
        let theme = settings.effectiveTheme
        let language = AppLanguage.code
        let sample = String(localized: "Take your time. This is your page, and it changes while you choose.")
        let styled = SettingsText.attributed(sample, settings: settings, fontId: settings.fontId, language: language)
        let column = SettingsText.columnInfo(settings: settings, fontId: settings.fontId, language: language,
                                             available: width - Self.inset * 2)
        let size = SettingsText.layoutSize(styled, width: column.width, maxLines: maxLines)
        let lines = SettingsText.lineBoxes(styled, width: column.width, maxLines: maxLines)
        let boxes = Ruler.boxes(mode: drawn.ruler, theme: theme, lines: lines, active: 0,
                                pageHeight: Double(size.height), dim: min(drawn.lightboxDim, theme.maxDimAlpha))
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return ZStack(alignment: .topLeading) {
            RulerLayer(boxes: boxes, side: .behindText, columnWidth: size.width, pageHeight: size.height)
            SettingsTextRepresentable(attributed: styled, maxLines: maxLines, label: sample, language: language, size: size)
                .frame(width: size.width, height: size.height, alignment: .topLeading)
            RulerLayer(boxes: boxes, side: .aboveText, columnWidth: size.width, pageHeight: size.height)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .overlay(alignment: .topLeading) {
            if drawn.marginGuide {
                Rectangle()
                    .fill(Color(hex: Contrast.mix(theme.text, theme.bg, alpha: 0.18)))
                    .frame(width: 1, height: size.height)
                    .offset(x: -Self.guideGap)
                    .accessibilityHidden(true)
            }
        }
        .padding(Self.inset)
        .frame(maxWidth: .infinity)
        .background(shape.fill(theme.bgColor))
        .clipShape(shape)
        .overlay(shape.strokeBorder(theme.borderColor, lineWidth: 1))
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Live preview"))
        .accessibilityValue(Text(verbatim: sample))
    }
}
