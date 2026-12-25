import SwiftUI
import DRCore

/// A few words drawn as the reader would draw them with `settings`: font, size, spacing, and a gray bar behind one line.
struct WelcomeSample: View {
    let text: Text
    let settings: ReaderSettings
    /// The line that has the gray bar, counted from 0. nil draws none.
    var barLine: Int?

    @Environment(\.drTheme) private var theme
    /// Grows the gaps with the text size.
    @ScaledMetric(relativeTo: .body) private var unit: CGFloat = 1

    var body: some View {
        let face = ReaderFont.byId(settings.fontId)
        let size = ReaderFace.matchedSize(face, sizePt: settings.sizePt)
        let font = ReaderFace.scaled(face, size: size, relativeTo: .body)
        let gap = max(0, CGFloat(settings.sizePt) * CGFloat(settings.lineHeight - ReaderFont.referenceLineEm)) * unit
        let kerning = CGFloat(face.addedLetterEm(settings.letterEm)) * size * unit

        ZStack(alignment: .topLeading) {
            if let barLine { bar(line: barLine, font: font, gap: gap) }
            text
                .font(font)
                .kerning(kerning)
                .foregroundStyle(theme.textColor)
                .lineSpacing(gap)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, gap / 2)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Empty lines of the same font push the bar down to its line, so it fits whatever the text size is.
    private func bar(line: Int, font: Font, gap: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if line > 0 {
                Text(verbatim: Array(repeating: " ", count: line).joined(separator: "\n"))
                    .font(font)
                    .lineSpacing(gap)
                    .hidden()
                Color.clear.frame(height: gap)
            }
            Text(verbatim: " ")
                .font(font)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, gap / 2)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.barColor))
        }
        .accessibilityHidden(true)
    }
}

/// A small drawing of one of the two layouts, made of plain shapes in the page's colours.
struct WelcomeLayoutDrawing: View {
    let layout: ReadingLayout

    @Environment(\.drTheme) private var theme

    var body: some View {
        Painted(area: .library) { paint in
            VStack(alignment: .leading, spacing: 10) {
                if layout == .pages {
                    lines([0.85, 0.95, 0.8, 0.9, 0.7])
                    picture(paint)
                    lines([0.8])
                    Spacer(minLength: 0)
                    Text("Next")
                        .font(ChromeFont.label(.footnote, bold: true))
                        .foregroundStyle(paint.onFill)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(paint.fill))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                } else {
                    lines([0.95, 0.8])
                    picture(paint)
                    lines([0.8, 0.9, 0.7, 0.85, 0.95, 0.8, 0.9, 0.75])
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .frame(height: 260, alignment: .top)
            .overlay(alignment: .bottomTrailing) {
                if layout == .scroll {
                    Image(systemName: "arrow.down")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(paint.ink)
                        .padding(10)
                }
            }
            .background(theme.bgColor)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(theme.borderColor, lineWidth: 1))
        }
        // A picture of a page, not words to read: it keeps its size.
        .dynamicTypeSize(.large)
        .accessibilityHidden(true)
    }

    private func lines(_ widths: [CGFloat]) -> some View {
        ForEach(widths.indices, id: \.self) { index in
            GeometryReader { space in
                Capsule()
                    .fill(theme.mutedColor)
                    .frame(width: space.size.width * widths[index])
            }
            .frame(height: 5)
        }
    }

    private func picture(_ paint: AreaPaint) -> some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(paint.tint)
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(theme.borderColor, lineWidth: 1))
            .frame(height: 76)
    }
}
