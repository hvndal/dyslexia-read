import SwiftUI
import DRCore

// The app's own bars, built on `chromeGlass`. They are ordinary static views, not system bars: the system tab bar and
// toolbars move, glow and stretch on touch, and there is no public way to switch that off. Every piece here:
// - keeps its size in every state (both states are laid out, one of them hidden), so nothing jumps and the glass never
//   has a new shape to move to;
// - shows a chosen state with a word and a check mark, on a solid block;
// - has 44 pt targets, a word next to every symbol, a focus ring and VoiceOver traits.

/// Numbers shared by the bars.
enum ChromeMetrics {
    /// Outer corner of a floating bar.
    static let barRadius: CGFloat = 28
    /// Space between a bar's edge and the blocks inside it.
    static let barInset: CGFloat = 6
    /// Corner of a block inside a bar: outer corner minus the inset, so the two curves run parallel.
    static let blockRadius: CGFloat = barRadius - barInset
    /// Smallest height of a control inside a bar.
    static let controlHeight: CGFloat = 52
    /// Side margin of a floating bar on iPhone. Narrower than the text margin, so tab words fit in every language.
    static let barMarginPhone: CGFloat = 16
}

/// Columns side by side. Equal when the widest word allows it; otherwise each column gets the width its word needs plus an
/// equal share of what is left. Its ideal width is what the words really need, so `ViewThatFits` only turns to stacked
/// rows when they truly do not fit. (Three equal columns would already give up on "Einstellungen" or "Configuración" on a
/// normal iPhone.)
struct FairColumnRow: Layout {
    var spacing: CGFloat = 4

    /// Pure, so it can be tested without a screen.
    static func widths(ideal: [CGFloat], total: CGFloat, spacing: CGFloat) -> [CGFloat] {
        guard let widest = ideal.max() else { return [] }
        let count = CGFloat(ideal.count)
        let room = max(0, total - spacing * (count - 1))
        if widest * count <= room { return ideal.map { _ in room / count } }
        let share = max(0, room - ideal.reduce(0, +)) / count
        return ideal.map { $0 + share }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let needed = sizes.map(\.width).reduce(0, +) + spacing * CGFloat(subviews.count - 1)
        let given = proposal.width.flatMap { $0.isFinite ? $0 : nil }
        return CGSize(width: given ?? needed, height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let ideal = subviews.map { $0.sizeThatFits(.unspecified).width }
        let columns = Self.widths(ideal: ideal, total: bounds.width, spacing: spacing)
        var x = bounds.minX
        for (subview, width) in zip(subviews, columns) {
            subview.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading,
                          proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width + spacing
        }
    }
}

// MARK: - Dock

/// The one bar shape at the bottom of a screen: a floating rounded bar, or, with "Liquid Glass bars" off, a flat strip with
/// a hairline.
struct ChromeDock<Content: View>: View {
    let theme: Theme
    /// `settings.glassChrome`
    let floating: Bool
    let margin: CGFloat
    let backdrop: ChromeBackdrop
    let maxWidth: CGFloat
    private let content: Content

    @Environment(\.drChromeLook) private var look

    init(theme: Theme, floating: Bool, margin: CGFloat, backdrop: ChromeBackdrop, maxWidth: CGFloat = 560,
         @ViewBuilder content: () -> Content) {
        self.theme = theme
        self.floating = floating
        self.margin = margin
        self.backdrop = backdrop
        self.maxWidth = maxWidth
        self.content = content()
    }

    /// The strip behind the bar. Content only shows around the bar when the glass is really there to float over it.
    private var strip: Color {
        switch backdrop {
        case .page: return .clear
        case .strip: return theme.bgColor
        case .content: return look == .glass ? .clear : theme.bgColor
        }
    }

    var body: some View {
        if floating {
            content
                .padding(ChromeMetrics.barInset)
                .chromeGlass(theme, enabled: true,
                             in: RoundedRectangle(cornerRadius: ChromeMetrics.barRadius, style: .continuous),
                             over: backdrop)
                .frame(maxWidth: maxWidth)
                .padding(.horizontal, margin)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(strip)
        } else {
            VStack(spacing: 0) {
                HairlineRule(theme: theme)
                content
                    .frame(maxWidth: maxWidth)
                    .padding(.horizontal, margin)
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity)
            }
            .background(theme.bgColor)
        }
    }
}

// MARK: - Tab bar

struct ChromeTab<ID: Hashable>: Identifiable {
    let id: ID
    let title: LocalizedStringKey
    /// An SF Symbol. Always shown with the title.
    let symbol: String
    let area: AppArea
}

/// Library, Study, Settings. The chosen tab has a bold word on a solid block in its area's colour.
///
/// Backdrop: `.content` on the library (covers scroll behind it), `.strip` on screens that are mostly words (Study,
/// Settings).
struct ChromeTabBar<ID: Hashable>: View {
    let theme: Theme
    /// `settings.glassChrome`
    let floating: Bool
    let margin: CGFloat
    let tabs: [ChromeTab<ID>]
    let selected: ID
    let backdrop: ChromeBackdrop
    let onSelect: (ID) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.drAreaStrength) private var strength

    var body: some View {
        // Up to the largest ordinary text size the bar is one row, and its words stop growing at the size where all three
        // still fit in every language. At the accessibility sizes it becomes full-width rows with much larger words. Beyond
        // the last step a long press shows the tab in the large content viewer.
        let largest: DynamicTypeSize = typeSize.isAccessibilitySize ? .accessibility2 : .xLarge
        ChromeDock(theme: theme, floating: floating, margin: margin, backdrop: backdrop, maxWidth: 480) {
            if typeSize.isAccessibilitySize {
                stacked
            } else {
                // A very narrow screen may still need the rows. A word is never cut off.
                ViewThatFits(in: .horizontal) {
                    FairColumnRow {
                        ForEach(tabs) { tab($0, inRow: true) }
                    }
                    stacked
                }
            }
        }
        .dynamicTypeSize(...largest)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }

    private var stacked: some View {
        VStack(spacing: 4) {
            ForEach(tabs) { tab($0, inRow: false) }
        }
    }

    private func tab(_ item: ChromeTab<ID>, inRow: Bool) -> some View {
        let isSelected = item.id == selected
        return Button {
            if !isSelected { onSelect(item.id) }
        } label: {
            ZStack {
                label(item, selected: isSelected, inRow: inRow)
                label(item, selected: !isSelected, inRow: inRow)
                    .hidden()
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: ChromeMetrics.controlHeight)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: ChromeMetrics.blockRadius, style: .continuous)
                        .fill(theme.washColor(item.area, strength))
                }
            }
        }
        .buttonStyle(ReaderControlStyle(theme: theme, tint: isSelected ? theme.inkColor(item.area, strength) : nil))
        .accessibilityLabel(Text(item.title))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Label(item.title, systemImage: item.symbol)
        }
    }

    @ViewBuilder
    private func label(_ item: ChromeTab<ID>, selected: Bool, inRow: Bool) -> some View {
        if inRow {
            VStack(spacing: 2) {
                symbol(item)
                word(item, selected: selected)
            }
        } else {
            HStack(spacing: 10) {
                symbol(item)
                word(item, selected: selected)
            }
        }
    }

    private func symbol(_ item: ChromeTab<ID>) -> some View {
        Image(systemName: item.symbol)
            .imageScale(.large)
            .accessibilityHidden(true)
    }

    private func word(_ item: ChromeTab<ID>, selected: Bool) -> some View {
        Text(item.title)
            .lineLimit(1)
            .font(ChromeFont.label(.footnote, bold: selected))
            .fixedSize()
    }
}

// MARK: - A choice of two or three (Pages or Scroll)

struct ChromeOption<ID: Hashable>: Identifiable {
    let id: ID
    let title: LocalizedStringKey
}

/// A small switch between two or three words, for example Pages and Scroll. The chosen one is a solid accent block with a
/// check mark.
struct ChromeSwitch<ID: Hashable>: View {
    let theme: Theme
    /// What is being chosen, for VoiceOver: "Page or scroll".
    let name: LocalizedStringKey
    let options: [ChromeOption<ID>]
    let selected: ID
    var backdrop: ChromeBackdrop = .page
    let onSelect: (ID) -> Void

    var body: some View {
        // 44 pt high, like the Back and Comfort capsules beside it, so the reader's top bar keeps its height.
        HStack(spacing: 0) {
            ForEach(options) { segment($0) }
        }
        .chromeGlass(theme, enabled: true, in: Capsule(), over: backdrop)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(name))
    }

    private func segment(_ option: ChromeOption<ID>) -> some View {
        let isSelected = option.id == selected
        return Button {
            if !isSelected { onSelect(option.id) }
        } label: {
            ZStack {
                label(option, selected: isSelected)
                label(option, selected: !isSelected)
                    .hidden()
            }
            .padding(.horizontal, 14)
            .frame(minWidth: AppMetrics.minTarget, minHeight: AppMetrics.minTarget)
            .background {
                if isSelected {
                    Capsule().fill(theme.accentColor).padding(4)
                }
            }
        }
        .buttonStyle(ReaderControlStyle(theme: theme, tint: isSelected ? theme.accentTextColor : nil))
        .accessibilityLabel(Text(option.title))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func label(_ option: ChromeOption<ID>, selected: Bool) -> some View {
        HStack(spacing: 4) {
            if selected {
                Image(systemName: "checkmark")
                    .imageScale(.small)
                    .accessibilityHidden(true)
            }
            Text(option.title)
                .lineLimit(1)
        }
        .font(ChromeFont.label(.subheadline, bold: selected))
        .fixedSize()
    }
}

// MARK: - Session timer chip

/// Shows that a study session is running and opens it. Whole minutes only: it changes once a minute and nothing counts
/// down in seconds. As wide at 5 minutes as at the longest session, so it never moves its neighbours.
struct ChromeSessionChip: View {
    let theme: Theme
    /// nil draws nothing but keeps the place, so the reader's bar never changes height when a session ends (a new height
    /// would typeset the page again).
    let minutesLeft: Int?
    /// The longest session a person can choose.
    var longestMinutes: Int = 90
    var backdrop: ChromeBackdrop = .page
    let onOpen: () -> Void

    var body: some View {
        if let minutesLeft {
            Button(action: onOpen) { label(minutesLeft) }
                .buttonStyle(ReaderControlStyle(theme: theme))
                .chromeGlass(theme, enabled: true, in: Capsule(), over: backdrop, area: .study)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityLabel(Text("Study session"))
                .accessibilityValue(Text(StudyWords.timeLeft(minutesLeft)))
                .accessibilityHint(Text("Opens the session"))
        } else {
            label(longestMinutes)
                .fixedSize(horizontal: true, vertical: false)
                .hidden()
        }
    }

    private func label(_ minutes: Int) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "timer")
                .imageScale(.small)
                .accessibilityHidden(true)
            ZStack(alignment: .leading) {
                words(minutes)
                words(longestMinutes)
                    .hidden()
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: AppMetrics.minTarget)
    }

    private func words(_ minutes: Int) -> some View {
        Text("\(minutes) min left")
            .font(ChromeFont.label(.subheadline, bold: true))
            .monospacedDigit()
            .lineLimit(1)
    }
}

// MARK: - Action bar (the page of a book)

struct ChromeAction: Identifiable {
    let id: String
    let title: LocalizedStringKey
    let symbol: String
    /// nil: a quiet action without a block.
    var area: AppArea?
    let run: () -> Void
}

/// One main action as a solid block in its area's colour, and up to two others beside it, each a solid block in its own.
struct ChromeActionBar: View {
    let theme: Theme
    /// `settings.glassChrome`
    let floating: Bool
    let margin: CGFloat
    let main: ChromeAction
    var mainArea: AppArea = .read
    let others: [ChromeAction]
    /// The page of a book is text that scrolls, so a strip is the default.
    var backdrop: ChromeBackdrop = .strip

    @Environment(\.drAreaStrength) private var strength

    var body: some View {
        ChromeDock(theme: theme, floating: floating, margin: margin, backdrop: backdrop) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) {
                    mainButton
                    ForEach(others) { quiet($0) }
                }
                VStack(spacing: 4) {
                    mainButton
                    ForEach(others) { quiet($0) }
                }
            }
        }
    }

    private var mainButton: some View {
        Button(action: main.run) {
            words(main, bold: true)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, minHeight: ChromeMetrics.controlHeight)
                .background(AreaPaint(theme: theme, area: mainArea, strength: strength).fill,
                            in: RoundedRectangle(cornerRadius: ChromeMetrics.blockRadius, style: .continuous))
        }
        .buttonStyle(ReaderControlStyle(theme: theme, tint: AreaPaint(theme: theme, area: mainArea, strength: strength).onFill))
    }

    private func quiet(_ action: ChromeAction) -> some View {
        let paint = action.area.map { AreaPaint(theme: theme, area: $0, strength: strength) }
        return Button(action: action.run) {
            words(action, bold: paint != nil)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: ChromeMetrics.controlHeight)
                .background(paint?.fill ?? Color.clear,
                            in: RoundedRectangle(cornerRadius: ChromeMetrics.blockRadius, style: .continuous))
        }
        .buttonStyle(ReaderControlStyle(theme: theme, tint: paint?.onFill))
    }

    private func words(_ action: ChromeAction, bold: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: action.symbol)
                .accessibilityHidden(true)
            Text(action.title)
                .lineLimit(1)
        }
        .font(ChromeFont.label(.body, bold: bold))
        .fixedSize()
    }
}

// MARK: - Panel (instead of a sheet)

/// A short choice that would be a sheet elsewhere. Solid, because it holds words to read. It is there at once and gone at
/// once: no slide, no drag, no glass.
struct ChromePanel<Content: View>: View {
    let theme: Theme
    let title: LocalizedStringKey
    let onClose: () -> Void
    private let content: Content

    init(theme: Theme, title: LocalizedStringKey, onClose: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.theme = theme
        self.title = title
        self.onClose = onClose
        self.content = content()
    }

    private let shape = RoundedRectangle(cornerRadius: ChromeMetrics.barRadius, style: .continuous)

    var body: some View {
        ZStack(alignment: .bottom) {
            Color(hex: DimmerScrim.color(for: theme))
                .opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)
                .accessibilityHidden(true)

            // Scrolls only when very large text would not fit.
            ViewThatFits(in: .vertical) {
                inside
                ScrollView { inside }
            }
            .background(theme.surfaceColor, in: shape)
            .overlay(shape.strokeBorder(theme.borderColor, lineWidth: AppMetrics.outline))
            .frame(maxWidth: 520)
            .padding(12)
        }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onClose)
    }

    private var inside: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(title)
                    .font(ChromeFont.serifTitle(.title2))
                    .foregroundStyle(theme.textColor)
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button(action: onClose) { Text("Close") }
                    .buttonStyle(ThemedButtonStyle(theme: theme, kind: .quiet))
            }
            content
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
