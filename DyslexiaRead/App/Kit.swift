import SwiftUI
import DRCore

// The parts every screen is made of (docs/CONTRACT-R5.md sections 4 and 5, Figma page "Screens").
//
// A screen says once which area it belongs to: `.environment(\.drArea, .study)`. Its buttons, cards and marks then take
// that area's colours on the page colour the person has chosen. Rules kept by every part here:
// - a chosen state is a word plus a check mark, never colour alone;
// - a symbol always stands beside a word;
// - targets are at least 44 pt;
// - nothing moves: the pressed state is an instant tint.
//
// Fixed words are `LocalizedStringKey`. What may come from a person or a book is a `Text`, so a title is never looked up in
// the string catalog: pass `Text(verbatim: document.title)`.

// MARK: - The area of a screen

private struct DRAreaKey: EnvironmentKey { static let defaultValue: AppArea = .library }
private struct DRAreaStrengthKey: EnvironmentKey { static let defaultValue: AreaColorStrength = .full }

extension EnvironmentValues {
    /// The area this screen or card belongs to.
    var drArea: AppArea {
        get { self[DRAreaKey.self] }
        set { self[DRAreaKey.self] = newValue }
    }
    /// `settings.areaColors`, set by RootView.
    var drAreaStrength: AreaColorStrength {
        get { self[DRAreaStrengthKey.self] }
        set { self[DRAreaStrengthKey.self] = newValue }
    }
}

/// One area's colours on the current page.
struct AreaPaint {
    let theme: Theme
    let area: AppArea
    var strength: AreaColorStrength = .full

    /// Words, symbols and outlines.
    var ink: Color { Color(hex: theme.areaInk(area, strength)) }
    /// A soft card.
    var tint: Color { Color(hex: theme.areaTint(area, strength)) }
    /// Small words on the soft card.
    var small: Color { Color(hex: theme.muted(on: theme.areaTint(area, strength))) }
    /// A solid button.
    var fill: Color { Color(hex: theme.areaFill(area, strength)) }
    /// Words on a solid button.
    var onFill: Color { Color(hex: theme.onArea(area, strength)) }
    /// The outline of a solid button: only dark pages need one.
    var fillEdge: Color { theme.dark ? ink : Color.clear }
    /// A cloth cover.
    var cover: Color { Color(hex: theme.areaCover(area)) }
}

/// Hands the current page's colours for an area to a view.
struct Painted<Content: View>: View {
    var area: AppArea?
    @ViewBuilder let content: (AreaPaint) -> Content

    @Environment(\.drTheme) private var theme
    @Environment(\.drArea) private var screenArea
    @Environment(\.drAreaStrength) private var strength

    var body: some View {
        content(AreaPaint(theme: theme, area: area ?? screenArea, strength: strength))
    }
}

// MARK: - Page

/// A page of words and cards that scrolls. Margins and width are the same on every screen.
struct ScreenScroll<Content: View>: View {
    var spacing: CGFloat = 16
    var maxWidth: CGFloat = 640
    @ViewBuilder let content: Content

    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: spacing) {
                content
            }
            .frame(maxWidth: maxWidth, alignment: .leading)
            .padding(.horizontal, sizeClass == .regular ? AppMetrics.marginPad : AppMetrics.marginPhone)
            .padding(.top, 8)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .plainScrollEdges()
    }
}

/// The large serif title of a screen.
struct ScreenTitle: View {
    let title: Text
    @Environment(\.drTheme) private var theme

    init(_ title: LocalizedStringKey) { self.title = Text(title) }
    init(_ title: Text) { self.title = title }

    var body: some View {
        title
            .font(ChromeFont.serifTitle(.largeTitle))
            .foregroundStyle(theme.textColor)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A serif title above a group, with an optional word button at the end of the line ("See all 24").
struct SectionTitle: View {
    let title: LocalizedStringKey
    var link: Text?
    var action: (() -> Void)?
    @Environment(\.drTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ title: LocalizedStringKey, link: Text? = nil, action: (() -> Void)? = nil) {
        self.title = title
        self.link = link
        self.action = action
    }

    var body: some View {
        let row = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        row {
            Text(title)
                .font(ChromeFont.serifTitle(.title2))
                .foregroundStyle(theme.textColor)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            if let link, let action {
                Button(action: action) { link }
                    .buttonStyle(AreaButtonStyle(kind: .plain, fillsWidth: false, compact: true))
            }
        }
        .padding(.top, 8)
    }
}

/// One or two sentences under a title.
struct ScreenNote: View {
    let text: Text
    @Environment(\.drTheme) private var theme

    init(_ text: LocalizedStringKey) { self.text = Text(text) }
    init(_ text: Text) { self.text = text }

    var body: some View {
        text
            .font(ChromeFont.label(.body))
            .foregroundStyle(theme.mutedColor)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Small words at the end of a page.
struct SmallPrint: View {
    let text: Text
    @Environment(\.drTheme) private var theme

    init(_ text: LocalizedStringKey) { self.text = Text(text) }
    init(_ text: Text) { self.text = text }

    var body: some View {
        text
            .font(ChromeFont.label(.subheadline))
            .foregroundStyle(theme.mutedColor)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Back, with the name of the place it leads to.
struct BackButton: View {
    /// nil: the way back of the app model.
    var title: LocalizedStringKey?
    var action: (() -> Void)?

    @Environment(AppModel.self) private var model
    @Environment(\.drTheme) private var theme

    var body: some View {
        Painted { paint in
            Button {
                if let action { action() } else { model.back() }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.backward")
                        .imageScale(.medium)
                        .accessibilityHidden(true)
                    Text(title ?? model.backTitle)
                }
                .font(ChromeFont.label(.body, bold: true))
                .foregroundStyle(paint.ink)
                .frame(minHeight: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressTintStyle())
        }
        .keyboardShortcut(.escape, modifiers: [])
        .padding(.leading, -4)
    }
}

extension AppModel {
    /// Where Back leads, in words.
    var backTitle: LocalizedStringKey {
        switch history.last ?? tab.route {
        case .library, .onboarding: return LocalizedStringKey("Library")
        case .study: return LocalizedStringKey("Study")
        case .settings: return settingsPage.title
        case .reader, .findPlace: return LocalizedStringKey("Back to the page")
        case .gallery, .book: return LocalizedStringKey("Books")
        case .tryHub, .compare, .calibration: return LocalizedStringKey("Try")
        case .addText, .paste, .importReport, .ownSession, .chooseText, .plus: return LocalizedStringKey("Back")
        }
    }
}

// MARK: - Buttons

/// The button look of the redesign: a pill in the area's colour. At least 52 pt high (44 when compact).
struct AreaButtonStyle: ButtonStyle {
    enum Kind {
        /// The one main action of a screen or card.
        case solid
        /// A second action of the same area.
        case tint
        /// A neutral action: page panel with an outline.
        case line
        /// Only words.
        case plain
    }

    var kind: Kind = .solid
    var area: AppArea?
    var fillsWidth = true
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        AreaButtonBody(configuration: configuration, kind: kind, area: area, fillsWidth: fillsWidth, compact: compact)
    }
}

private struct AreaButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let kind: AreaButtonStyle.Kind
    let area: AppArea?
    let fillsWidth: Bool
    let compact: Bool

    @Environment(\.drTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        Painted(area: area) { paint in
            let shape = RoundedRectangle(cornerRadius: compact ? 22 : 28, style: .continuous)
            configuration.label
                .font(ChromeFont.label(compact ? .subheadline : .body, bold: true))
                .foregroundStyle(words(paint))
                .multilineTextAlignment(.center)
                .padding(.horizontal, kind == .plain ? 4 : (compact ? 16 : 20))
                .padding(.vertical, compact ? 8 : 12)
                .frame(minWidth: AppMetrics.minTarget, maxWidth: fillsWidth ? CGFloat.infinity : nil,
                       minHeight: compact ? AppMetrics.minTarget : 52)
                .background(shape.fill(back(paint)))
                .overlay(shape.strokeBorder(edge(paint), lineWidth: kind == .solid ? 1.5 : AppMetrics.outline))
                .overlay {
                    if isFocused { shape.strokeBorder(theme.textColor, lineWidth: 3) }
                }
                .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.45)
                .contentShape(shape)
                .focusEffectDisabled()
        }
    }

    private func words(_ paint: AreaPaint) -> Color {
        switch kind {
        case .solid: return paint.onFill
        case .tint, .plain: return paint.ink
        case .line: return theme.textColor
        }
    }

    private func back(_ paint: AreaPaint) -> Color {
        switch kind {
        case .solid: return paint.fill
        case .tint: return paint.tint
        case .line: return theme.surfaceColor
        case .plain: return Color.clear
        }
    }

    private func edge(_ paint: AreaPaint) -> Color {
        switch kind {
        case .solid: return paint.fillEdge
        case .line: return theme.borderColor
        case .tint, .plain: return Color.clear
        }
    }
}

/// A word with an optional symbol before it, in an `AreaButtonStyle` pill.
struct AreaButton: View {
    let title: Text
    var symbol: String?
    var kind: AreaButtonStyle.Kind
    var area: AppArea?
    var fillsWidth: Bool
    var compact: Bool
    let action: () -> Void

    init(_ title: LocalizedStringKey, symbol: String? = nil, kind: AreaButtonStyle.Kind = .solid, area: AppArea? = nil,
         fillsWidth: Bool = true, compact: Bool = false, action: @escaping () -> Void) {
        self.init(Text(title), symbol: symbol, kind: kind, area: area, fillsWidth: fillsWidth, compact: compact, action: action)
    }

    init(_ title: Text, symbol: String? = nil, kind: AreaButtonStyle.Kind = .solid, area: AppArea? = nil,
         fillsWidth: Bool = true, compact: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.kind = kind
        self.area = area
        self.fillsWidth = fillsWidth
        self.compact = compact
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol {
                    Image(systemName: symbol)
                        .accessibilityHidden(true)
                }
                title
            }
        }
        .buttonStyle(AreaButtonStyle(kind: kind, area: area, fillsWidth: fillsWidth, compact: compact))
    }
}

/// For rows and cards that are one big button: an instant tint while pressed, a ring for keyboard focus, no look of its own.
struct PressTintStyle: ButtonStyle {
    var radius: CGFloat = 16

    func makeBody(configuration: Configuration) -> some View {
        PressTintBody(configuration: configuration, radius: radius)
    }
}

private struct PressTintBody: View {
    let configuration: ButtonStyleConfiguration
    let radius: CGFloat

    @Environment(\.drTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.45)
            .overlay {
                if isFocused {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(theme.textColor, lineWidth: 3)
                }
            }
            .contentShape(Rectangle())
            .focusEffectDisabled()
    }
}

// MARK: - Cards and marks

/// A soft card in the area's colour that keeps together what belongs together.
struct AreaCard<Content: View>: View {
    var area: AppArea?
    var spacing: CGFloat = 12
    @ViewBuilder let content: Content

    var body: some View {
        Painted(area: area) { paint in
            VStack(alignment: .leading, spacing: spacing) {
                content
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(paint.tint))
        }
    }
}

/// A symbol on a solid square, at the start of a row. Always beside a word.
struct IconTile: View {
    let symbol: String
    var area: AppArea?
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 40

    var body: some View {
        Painted(area: area) { paint in
            Image(systemName: symbol)
                .font(.system(size: side * 0.45, weight: .semibold))
                .foregroundStyle(paint.onFill)
                .frame(width: side, height: side)
                .background(RoundedRectangle(cornerRadius: side * 0.27, style: .continuous).fill(paint.fill))
        }
        .accessibilityHidden(true)
    }
}

/// "Plus", before anything that needs Lagom Plus is tapped. Show it only while Plus is not unlocked.
struct PlusTag: View {
    var area: AppArea?
    @Environment(\.drTheme) private var theme

    var body: some View {
        Painted(area: area) { paint in
            HStack(spacing: 4) {
                Image(systemName: "star")
                    .imageScale(.small)
                    .accessibilityHidden(true)
                Text("Plus")
            }
            .font(ChromeFont.label(.footnote, bold: true))
            .foregroundStyle(paint.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(theme.bgColor))
        }
        .fixedSize()
        .accessibilityLabel(Text("Part of Lagom Plus"))
    }
}

/// A check mark and "Selected". VoiceOver hears it from the row's own trait.
struct SelectedMark: View {
    var body: some View {
        Painted { paint in
            HStack(spacing: 5) {
                Image(systemName: "checkmark")
                    .imageScale(.small)
                Text("Selected")
            }
            .font(ChromeFont.label(.footnote, bold: true))
            .foregroundStyle(paint.ink)
        }
        .fixedSize()
        .accessibilityHidden(true)
    }
}

/// How far a text has been read, 0 to 1. Say the number in words beside it.
struct ProgressBar: View {
    let fraction: Double
    var height: CGFloat = 4
    @Environment(\.drTheme) private var theme

    var body: some View {
        Painted { paint in
            GeometryReader { space in
                ZStack(alignment: .leading) {
                    Capsule().fill(theme.borderColor)
                    Capsule().fill(paint.ink)
                        .frame(width: fraction > 0 ? max(height, space.size.width * min(1, fraction)) : 0)
                }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

// MARK: - Rows

/// Side by side, or one below the other at the accessibility text sizes, where words need the whole width.
struct RowStack<Content: View>: View {
    var spacing: CGFloat = 14
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 10) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(spacing: spacing) { content }
        }
    }
}

/// Title and detail, the words of a row.
struct RowWords: View {
    let title: Text
    var detail: Text?
    var bold = true
    /// On a tinted card small words may need a darker tone.
    var onTint = false
    @Environment(\.drTheme) private var theme

    var body: some View {
        Painted { paint in
            VStack(alignment: .leading, spacing: 2) {
                title
                    .font(ChromeFont.label(.body, bold: bold))
                    .foregroundStyle(theme.textColor)
                if let detail {
                    detail
                        .font(ChromeFont.label(.subheadline))
                        .foregroundStyle(onTint ? paint.small : theme.mutedColor)
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// A tinted card that leads somewhere: tile, words, and a chevron or "Plus". At the accessibility text sizes the words get a
/// line of their own.
struct AreaLink: View {
    let title: Text
    var detail: Text?
    let symbol: String
    let area: AppArea
    var needsPlus = false
    let action: () -> Void

    @Environment(\.drTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: action) {
            Painted(area: area) { paint in
                Group {
                    if typeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 14) {
                                IconTile(symbol: symbol, area: area)
                                Spacer(minLength: 0)
                                end
                            }
                            RowWords(title: title, detail: detail, onTint: true)
                        }
                    } else {
                        HStack(spacing: 14) {
                            IconTile(symbol: symbol, area: area)
                            RowWords(title: title, detail: detail, onTint: true)
                            end
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(paint.tint))
            }
        }
        .buttonStyle(PressTintStyle(radius: 18))
        .environment(\.drArea, area)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder private var end: some View {
        if needsPlus {
            PlusTag(area: area)
        } else {
            Image(systemName: "chevron.forward")
                .font(ChromeFont.label(.body, bold: true))
                .foregroundStyle(theme.textColor)
                .accessibilityHidden(true)
        }
    }
}

/// A plain row with a rule under it. Put anything at its end.
struct RuledRow<End: View>: View {
    var divider = true
    let title: Text
    var detail: Text?
    @ViewBuilder let end: End
    @Environment(\.drTheme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            RowStack {
                RowWords(title: title, detail: detail)
                end
            }
            .padding(.vertical, 12)
            if divider {
                HairlineRule(theme: theme)
            }
        }
    }
}

/// A row that opens a page.
struct LinkRow: View {
    let title: Text
    var detail: Text?
    var needsPlus = false
    var divider = true
    let action: () -> Void
    @Environment(\.drTheme) private var theme

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                HStack(spacing: 14) {
                    // The tag stands under long words rather than squeezing them.
                    RowStack {
                        RowWords(title: title, detail: detail)
                        if needsPlus { PlusTag() }
                    }
                    Painted { paint in
                        Image(systemName: "chevron.forward")
                            .font(ChromeFont.label(.body, bold: true))
                            .foregroundStyle(paint.ink)
                    }
                    .accessibilityHidden(true)
                }
                .padding(.vertical, 12)
                .frame(minHeight: 56)
                if divider { HairlineRule(theme: theme) }
            }
        }
        .buttonStyle(PressTintStyle(radius: 8))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// "On" with a check mark on a solid pill, or "Off" in an outline. The whole row is the button.
struct OnOffRow: View {
    let title: Text
    var detail: Text?
    let isOn: Bool
    /// Shows "Plus" in place of the state while the feature needs it.
    var needsPlus = false
    var divider = true
    let action: () -> Void
    @Environment(\.drTheme) private var theme

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                RowStack {
                    RowWords(title: title, detail: detail)
                    if needsPlus { PlusTag() } else { state }
                }
                .padding(.vertical, 12)
                .frame(minHeight: 56)
                if divider { HairlineRule(theme: theme) }
            }
        }
        .buttonStyle(PressTintStyle(radius: 8))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value)
        .accessibilityHint(detail ?? Text(verbatim: ""))
        .accessibilityAddTraits(needsPlus ? .isButton : [.isButton, .isToggle])
    }

    private var value: Text {
        if needsPlus { return Text("Part of Lagom Plus") }
        return isOn ? Text("On") : Text("Off")
    }

    private var state: some View {
        Painted { paint in
            ZStack {
                // Both words are laid out, so the row never changes when it is tapped.
                pill(on: true, paint).opacity(isOn ? 1 : 0)
                pill(on: false, paint).opacity(isOn ? 0 : 1)
            }
        }
    }

    private func pill(on: Bool, _ paint: AreaPaint) -> some View {
        HStack(spacing: 5) {
            if on {
                Image(systemName: "checkmark").imageScale(.small)
                Text("On")
            } else {
                Text("Off")
            }
        }
        .font(ChromeFont.label(.body, bold: on))
        .foregroundStyle(on ? paint.onFill : theme.textColor)
        .padding(.horizontal, 16)
        .frame(minHeight: AppMetrics.minTarget)
        .background(Capsule().fill(on ? paint.fill : theme.surfaceColor))
        .overlay(Capsule().strokeBorder(on ? paint.fillEdge : theme.borderColor, lineWidth: on ? 1.5 : 1))
        .fixedSize()
    }
}

/// A value with minus and plus. VoiceOver changes it with a swipe up or down.
struct StepRow: View {
    let title: Text
    let value: Text
    let canLess: Bool
    let canMore: Bool
    var divider = true
    let onLess: () -> Void
    let onMore: () -> Void

    var body: some View {
        RuledRow(divider: divider, title: title, detail: value) {
            HStack(spacing: 12) {
                step("minus", enabled: canLess, action: onLess)
                step("plus", enabled: canMore, action: onMore)
            }
            .fixedSize()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: if canMore { onMore() }
            case .decrement: if canLess { onLess() }
            @unknown default: break
            }
        }
    }

    private func step(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Painted { paint in
                Image(systemName: symbol)
                    .font(ChromeFont.label(.body, bold: true))
                    .foregroundStyle(paint.ink)
                    .frame(width: 52, height: 48)
                    .background(Capsule().fill(paint.tint))
            }
        }
        .buttonStyle(PressTintStyle(radius: 24))
        .disabled(!enabled)
    }
}

/// One of several choices. The chosen one has a tint, an outline, bold words, a check mark and "Selected".
struct ChoiceRow<Lead: View>: View {
    let title: Text
    var detail: Text?
    /// The face for the title, for a font that shows itself.
    var titleFont: Font?
    let selected: Bool
    let action: () -> Void
    @ViewBuilder let lead: Lead
    @Environment(\.drTheme) private var theme

    var body: some View {
        Button(action: action) {
            Painted { paint in
                RowStack {
                    lead
                    VStack(alignment: .leading, spacing: 2) {
                        title
                            .font(titleFont ?? ChromeFont.label(.body, bold: selected))
                            .foregroundStyle(theme.textColor)
                        if let detail {
                            detail
                                .font(ChromeFont.label(.subheadline))
                                .foregroundStyle(selected ? paint.small : theme.mutedColor)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if selected { SelectedMark() }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(minHeight: 56)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(selected ? paint.tint : Color.clear))
                .overlay {
                    if selected {
                        RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(paint.ink, lineWidth: 1.5)
                    }
                }
                .overlay(alignment: .bottom) {
                    if !selected { HairlineRule(theme: theme).padding(.horizontal, 14) }
                }
            }
        }
        .buttonStyle(PressTintStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

extension ChoiceRow where Lead == EmptyView {
    init(title: Text, detail: Text? = nil, titleFont: Font? = nil, selected: Bool, action: @escaping () -> Void) {
        self.init(title: title, detail: detail, titleFont: titleFont, selected: selected, action: action) { EmptyView() }
    }
}

/// A short choice as a pill: solid with a check mark when chosen. At the accessibility text sizes long words wrap inside it.
struct ChoicePill: View {
    let title: Text
    let selected: Bool
    var symbol: String?
    var fillsWidth = false
    let action: () -> Void
    @Environment(\.drTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    private let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    var body: some View {
        Button(action: action) {
            Painted { paint in
                ZStack {
                    // Laid out both ways, so pills keep their width when the choice changes.
                    label(chosen: true).opacity(selected ? 1 : 0)
                    label(chosen: false).opacity(selected ? 0 : 1)
                }
                .foregroundStyle(selected ? paint.onFill : theme.textColor)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .frame(maxWidth: fillsWidth ? CGFloat.infinity : nil, minHeight: 48)
                .background(shape.fill(selected ? paint.fill : theme.surfaceColor))
                .overlay(shape.strokeBorder(selected ? paint.fillEdge : theme.borderColor, lineWidth: selected ? 1.5 : 1))
            }
        }
        .buttonStyle(PressTintStyle(radius: 24))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    private func label(chosen: Bool) -> some View {
        HStack(spacing: 6) {
            if chosen {
                Image(systemName: "checkmark").imageScale(.small)
            } else if let symbol {
                Image(systemName: symbol).imageScale(.small)
            }
            title.multilineTextAlignment(.center)
        }
        .font(ChromeFont.label(.body, bold: chosen))
        .fixedSize(horizontal: !fillsWidth && !typeSize.isAccessibilitySize, vertical: true)
    }
}

/// Pills that wrap onto as many lines as they need.
struct WrapRow: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 10

    private func lines(_ sizes: [CGSize], width: CGFloat) -> [[Int]] {
        var out: [[Int]] = [], line: [Int] = [], used: CGFloat = 0
        for (i, size) in sizes.enumerated() {
            let next = line.isEmpty ? size.width : used + spacing + size.width
            if !line.isEmpty && next > width {
                out.append(line)
                line = [i]
                used = size.width
            } else {
                line.append(i)
                used = next
            }
        }
        if !line.isEmpty { out.append(line) }
        return out
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? 10_000
        let sizes = subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
        let rows = lines(sizes, width: width)
        var height: CGFloat = 0
        var widest: CGFloat = 0
        for row in rows {
            var rowHeight: CGFloat = 0
            var rowWidth: CGFloat = 0
            for index in row {
                let item = sizes[index]
                rowHeight = max(rowHeight, item.height)
                rowWidth += item.width
            }
            if row.count > 1 {
                rowWidth += spacing * CGFloat(row.count - 1)
            }
            height += rowHeight
            widest = max(widest, rowWidth)
        }
        let totalLineSpacing = lineSpacing * CGFloat(max(0, rows.count - 1))
        return CGSize(width: min(width, widest), height: height + totalLineSpacing)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)) }
        var y = bounds.minY
        for row in lines(sizes, width: bounds.width) {
            var x = bounds.minX
            let height = row.map { sizes[$0].height }.max() ?? 0
            for i in row {
                subviews[i].place(at: CGPoint(x: x, y: y + (height - sizes[i].height) / 2), anchor: .topLeading,
                                  proposal: ProposedViewSize(sizes[i]))
                x += sizes[i].width + spacing
            }
            y += height + lineSpacing
        }
    }
}

// MARK: - Covers

/// A cover: the book's picture, or cloth in an area's colour with the title on it.
struct BookCover: View {
    let image: UIImage?
    /// Shown on the cloth. Leave it out in rows, where the title stands beside the cover.
    var title: String?
    let cloth: AppArea
    var width: CGFloat = 120
    var radius: CGFloat = 10

    @Environment(\.drTheme) private var theme
    @Environment(AppModel.self) private var model

    private var height: CGFloat { (width * 1.317).rounded() }

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(width: width, height: height)
                    // A bright cover is the brightest thing on a dark page.
                    .opacity(model.settings.softPictures && theme.dark ? 0.7 : 1)
            } else {
                clothCover
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .accessibilityHidden(true)
    }

    private var clothCover: some View {
        ZStack {
            Color(hex: theme.areaCover(cloth))
            RoundedRectangle(cornerRadius: max(2, radius - 3), style: .continuous)
                .strokeBorder(Color(hex: theme.coverText).opacity(0.55), lineWidth: 1)
                .padding(max(3, width * 0.045))
            if let title {
                Text(verbatim: title)
                    .font(ChromeFont.serifTitle(.headline))
                    .foregroundStyle(Color(hex: theme.coverText))
                    .multilineTextAlignment(.center)
                    .lineLimit(4)
                    .minimumScaleFactor(0.7)
                    .padding(width * 0.12)
            }
        }
    }
}

extension AppArea {
    /// The cloth of a text without a picture. Always the same for the same text.
    static func cloth(for id: UUID) -> AppArea {
        let cloths: [AppArea] = [.study, .listen, .comfort, .library, .read, .tryout]
        return cloths[Int(id.uuid.0 ^ id.uuid.15) % cloths.count]
    }
}
