import SwiftUI
import UIKit
import DRCore

/// One of the two pages: the text set the way the reader would set it, on that look's page colour. The same view shows the
/// chosen look once more on the result.
struct ComparePage: View {
    /// 1 or 2. nil on the result, where there is only one.
    var number: Int?
    let text: String
    let settings: ReaderSettings
    /// Drawn on the second line, as if it were being read. Given on its own, because the Comfort filter can bring a guide
    /// into any page.
    var guide = RulerMode.off
    /// On the soft card of the Try screens in place of the page itself, for a look that has the page colour in common.
    var onTint = false
    /// Language of the text, for line height and VoiceOver.
    let language: String
    /// Width of the card; the text column is inside its padding.
    let width: CGFloat

    @Environment(\.drTheme) private var theme
    @Environment(\.drAreaStrength) private var strength
    @ScaledMetric(relativeTo: .body) private var badge: CGFloat = 34

    private static let padding: CGFloat = 18

    var body: some View {
        let page = settings.effectiveTheme
        let paint = AreaPaint(theme: page, area: .tryout, strength: strength)
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        VStack(alignment: .leading, spacing: 12) {
            if let number {
                Text(verbatim: String(number))
                    .font(ChromeFont.label(.body, bold: true))
                    .foregroundStyle(paint.onFill)
                    .frame(width: badge, height: badge)
                    .background(Circle().fill(paint.fill))
                    .overlay(Circle().strokeBorder(paint.fillEdge, lineWidth: 1.5))
                    .accessibilityLabel(number == 1 ? Text("Page 1") : Text("Page 2"))
            }
            sample(page)
        }
        .padding(Self.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(onTint ? paint.tint : page.bgColor))
        .overlay {
            if !onTint { shape.strokeBorder(theme.textColor, lineWidth: 1.5) }
        }
    }

    private func sample(_ page: Theme) -> some View {
        let styled = SettingsText.attributed(text, settings: settings, fontId: settings.fontId, language: language)
        let column = SettingsText.columnInfo(settings: settings, fontId: settings.fontId, language: language,
                                             available: max(80, width - Self.padding * 2))
        let size = SettingsText.layoutSize(styled, width: column.width, maxLines: 0)
        let lines = guide == .off ? [] : SettingsText.lineBoxes(styled, width: column.width, maxLines: 0)
        let boxes = Ruler.boxes(mode: guide, theme: page, lines: lines, active: 1, pageHeight: Double(size.height),
                                dim: min(settings.effective().lightboxDim, page.maxDimAlpha))
        return ZStack(alignment: .topLeading) {
            RulerLayer(boxes: boxes, side: .behindText, columnWidth: size.width, pageHeight: size.height)
            SettingsTextRepresentable(attributed: styled, maxLines: 0, label: text, language: language, size: size)
                .frame(width: size.width, height: size.height, alignment: .topLeading)
            RulerLayer(boxes: boxes, side: .aboveText, columnWidth: size.width, pageHeight: size.height)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .allowsHitTesting(false)
    }
}
