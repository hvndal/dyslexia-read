// The panel behind "Settings" in the reader. It lies over the lower part of the page, so every change is seen at once.
// Values in, closures out. It is there at once and gone at once.
//
// App-target code: written for the iOS 17 SDK.

import SwiftUI
import DRCore

struct QuickSettings: View {
    /// The drawn theme, so the Comfort filter's tint applies.
    let theme: Theme
    let settings: ReaderSettings
    /// The settings with one thing changed.
    let onChange: (ReaderSettings) -> Void
    let onFont: () -> Void
    let onAllSettings: () -> Void
    /// Labs, one word at a time. nil when it is not available.
    var onOneWord: (() -> Void)?
    /// "Done", a tap on the page, or the escape gesture.
    let onDone: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.drAreaStrength) private var strength

    /// The panel never takes more of the page than this.
    private static let share: CGFloat = 0.6
    private static let guides: [RulerMode] = [.off, .grey, .shade, .underline, .lightbox]

    private let shape = RoundedRectangle(cornerRadius: 32, style: .continuous)

    var body: some View {
        GeometryReader { space in
            ZStack(alignment: .bottom) {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onDone)
                    .accessibilityHidden(true)

                // Scrolls only when it does not fit.
                ViewThatFits(in: .vertical) {
                    inside
                    ScrollView(.vertical) { inside }
                }
                .background(theme.bgColor, in: shape)
                .clipShape(shape)
                .overlay(shape.strokeBorder(theme.borderColor, lineWidth: AppMetrics.outline))
                .contentShape(shape)
                .frame(maxWidth: 560)
                .padding(.horizontal, 8)
                .padding(.bottom, 4)
                .frame(maxHeight: space.size.height * Self.share, alignment: .bottom)
                .accessibilityAddTraits(.isModal)
                .accessibilityAction(.escape, onDone)
            }
        }
        .environment(\.drTheme, theme)
        .environment(\.drArea, .read)
    }

    private var inside: some View {
        VStack(alignment: .leading, spacing: 8) {
            RowStack {
                Text("Quick settings")
                    .font(ChromeFont.serifTitle(.title2))
                    .foregroundStyle(theme.textColor)
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                AreaButton("Done", area: .read, fillsWidth: false, compact: true, action: onDone)
                    .keyboardShortcut(.cancelAction)
            }

            RowStack(spacing: 10) {
                ChoicePill(title: Text("Pages"), selected: settings.layout == .pages, symbol: "book", fillsWidth: true) {
                    change { $0.layout = .pages }
                }
                ChoicePill(title: Text("Scroll"), selected: settings.layout == .scroll, symbol: "arrow.up.and.down",
                           fillsWidth: true) {
                    change { $0.layout = .scroll }
                }
            }

            StepRow(title: Text("Text size"), value: Text("\(settings.sizePt) points"),
                    canLess: settings.sizePt > Typo.sizePt.lowerBound,
                    canMore: settings.sizePt < Typo.sizePt.upperBound,
                    onLess: { change { $0.sizePt -= 1 } },
                    onMore: { change { $0.sizePt += 1 } })

            StepRow(title: Text("Space between lines"), value: lineWord,
                    canLess: ReaderWords.lineHeight(after: settings.lineHeight, step: -1) != nil,
                    canMore: ReaderWords.lineHeight(after: settings.lineHeight, step: 1) != nil,
                    onLess: { line(-1) }, onMore: { line(1) })

            StepRow(title: Text("Reading guide"), value: Text(settings.ruler.localizedLabel),
                    canLess: guideIndex > 0, canMore: guideIndex < Self.guides.count - 1,
                    onLess: { change { $0.ruler = Self.guides[guideIndex - 1] } },
                    onMore: { change { $0.ruler = Self.guides[guideIndex + 1] } })

            LinkRow(title: Text("Font"), detail: Text(verbatim: SettingsNames.font(settings.fontId)), action: onFont)

            if let onOneWord {
                LinkRow(title: Text("One word at a time"),
                        detail: Text("Shows the text one word at a time. A Labs experiment."), action: onOneWord)
            }

            colors

            Button(action: onAllSettings) {
                HStack(spacing: 8) {
                    Text("All settings")
                    Image(systemName: "chevron.forward")
                        .imageScale(.small)
                        .accessibilityHidden(true)
                }
                .font(ChromeFont.label(.body, bold: true))
                .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(ReaderControlStyle(theme: theme,
                                            tint: AreaPaint(theme: theme, area: .read, strength: strength).ink))
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var lineWord: Text {
        switch ReaderWords.lineStop(settings.lineHeight) {
        case 0: return Text("Compact")
        case 1: return Text("Open")
        case 2: return Text("Relaxed")
        default: return Text("Very relaxed")
        }
    }

    private var guideIndex: Int { Self.guides.firstIndex(of: settings.ruler) ?? 0 }

    // MARK: Page colours

    private var colors: some View {
        let columns = typeSize.isAccessibilitySize ? 1 : 2
        return VStack(alignment: .leading, spacing: 8) {
            Text("Page color")
                .font(ChromeFont.label(.body, bold: true))
                .foregroundStyle(theme.textColor)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: columns), spacing: 8) {
                ForEach(Theme.all) { color($0) }
            }
        }
        .padding(.top, 8)
    }

    private func color(_ option: Theme) -> some View {
        let chosen = settings.themeId == option.id
        let paint = AreaPaint(theme: theme, area: .read, strength: strength)
        let box = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return Button {
            change { $0.themeId = option.id }
        } label: {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(hex: option.bg))
                    .frame(width: 28, height: 28)
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(theme.mutedColor, lineWidth: AppMetrics.outline))
                    .accessibilityHidden(true)
                Text(option.localizedName)
                    .font(ChromeFont.label(.callout, bold: chosen))
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if chosen {
                    Image(systemName: "checkmark")
                        .imageScale(.small)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 48)
            .background(box.fill(chosen ? paint.tint : theme.surfaceColor))
            .overlay(box.strokeBorder(chosen ? paint.ink : theme.borderColor,
                                      lineWidth: chosen ? 2 : AppMetrics.outline))
        }
        .buttonStyle(ReaderControlStyle(theme: theme))
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    // MARK: Changes

    private func line(_ step: Int) {
        guard let next = ReaderWords.lineHeight(after: settings.lineHeight, step: step) else { return }
        change { $0.lineHeight = next }
    }

    private func change(_ edit: (inout ReaderSettings) -> Void) {
        var next = settings
        edit(&next)
        onChange(next)
    }
}
