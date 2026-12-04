import SwiftUI
import DRCore

// Building blocks shared by SettingsView and CalibrationView ("Nordic reader" direction,
// docs/CONTRACT-R2.md section 4): quiet rows, hairlines instead of boxes, serif section titles, labels in
// Atkinson Hyperlegible, no shadows, no gradients, nothing that moves.
//
// Why these exist instead of Form, Picker, Toggle and Stepper:
//  - system controls draw their own colours and animate their knobs, which breaks the zero-motion and
//    theme-colour-only rules
//  - the system Stepper is smaller than 44 pt
// Everything here is a plain Button or Text. A chosen state is always written in words ("Selected", "On")
// next to a check mark, never shown by colour alone.
//
// Localisation: every text parameter is a `Text`, so callers pass a literal (`Text("Text size")`), which
// SwiftUI looks up in the string catalog, or a core-provided name through the shell's explicit-key helpers.
// Nothing here turns a `String` variable into on-screen text.

// MARK: - Button styles

/// The look of a tappable row: no fill, a quiet tint while pressed (instant), a clear ring for keyboard focus.
/// At least 44 pt tall.
struct SettingsRowButtonStyle: ButtonStyle {
    let theme: Theme
    var fillsWidth: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        SettingsRowButtonBody(configuration: configuration, theme: theme, fillsWidth: fillsWidth)
    }
}

private struct SettingsRowButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let theme: Theme
    let fillsWidth: Bool

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .frame(
                minWidth: 44,
                maxWidth: fillsWidth ? CGFloat.infinity : nil,
                minHeight: 44,
                alignment: fillsWidth ? .leading : .center
            )
            .background(configuration.isPressed ? theme.surfaceColor : Color.clear)
            .overlay {
                if isFocused {
                    Rectangle().strokeBorder(theme.textColor, lineWidth: 2)
                }
            }
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(Rectangle())
            .focusEffectDisabled()
    }
}

// MARK: - Sections and lists

/// A titled block of the settings list. A 1 pt rule on top, a serif title, an optional muted note.
struct SettingsSection<Content: View>: View {
    let theme: Theme
    let title: Text
    var note: Text?
    let content: Content

    init(theme: Theme, title: Text, note: Text? = nil, @ViewBuilder content: () -> Content) {
        self.theme = theme
        self.title = title
        self.note = note
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Hairline(theme: theme, thickness: Metrics.outline)
            VStack(alignment: .leading, spacing: 8) {
                title
                    .font(ChromeFont.serifTitle(.title2))
                    .foregroundStyle(theme.textColor)
                    .accessibilityAddTraits(.isHeader)
                if let note = note {
                    note
                        .font(ChromeFont.label(.subheadline))
                        .foregroundStyle(theme.mutedColor)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.top, 24)
            .padding(.bottom, 16)
            content
        }
        .padding(.bottom, 32)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Rows with a 0.5 pt rule between them (none above the first or below the last).
struct SettingsList<Data: RandomAccessCollection, Row: View>: View {
    let theme: Theme
    let data: Data
    let row: (Data.Element) -> Row

    init(theme: Theme, data: Data, @ViewBuilder row: @escaping (Data.Element) -> Row) {
        self.theme = theme
        self.data = data
        self.row = row
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(data.enumerated()), id: \.offset) { pair in
                if pair.offset > 0 {
                    Hairline(theme: theme)
                }
                row(pair.element)
            }
        }
    }
}

/// A small bold heading inside a section ("Tint", "Tired-eyes reminder"), with an optional muted note.
struct SettingsSubheading: View {
    let theme: Theme
    let title: Text
    var note: Text?

    init(theme: Theme, title: Text, note: Text? = nil) {
        self.theme = theme
        self.title = title
        self.note = note
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            title
                .font(ChromeFont.label(.body, bold: true))
                .foregroundStyle(theme.textColor)
                .accessibilityAddTraits(.isHeader)
            if let note = note {
                note
                    .font(ChromeFont.label(.subheadline))
                    .foregroundStyle(theme.mutedColor)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 8)
    }
}

/// A short muted sentence under a control.
struct SettingsNote: View {
    let theme: Theme
    let text: Text

    var body: some View {
        text
            .font(ChromeFont.label(.subheadline))
            .foregroundStyle(theme.mutedColor)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Marks

/// A short word in a thin outline: "Strong", "Experimental". The meaning is in the word, not the colour.
struct SettingsBadge: View {
    let theme: Theme
    let text: Text

    var body: some View {
        text
            .font(ChromeFont.label(.footnote, bold: true))
            .foregroundStyle(theme.textColor)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(theme.textColor, lineWidth: 1)
            )
    }
}

/// A check mark with the word "Selected" beside it. Hidden from VoiceOver because the row carries the
/// "selected" trait already.
struct SettingsSelectedMark: View {
    let theme: Theme

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark")
                .imageScale(.small)
            Text("Selected")
        }
        .font(ChromeFont.label(.footnote, bold: true))
        .foregroundStyle(theme.textColor)
        .accessibilityHidden(true)
    }
}

// MARK: - Rows

/// One choice in a list: title, optional description, optional leading picture. The chosen row is bold and
/// carries a check mark and the word "Selected".
struct SettingsChoiceRow: View {
    let theme: Theme
    let title: Text
    var detail: Text?
    let selected: Bool
    /// Use this to show a reader font in its own face. Nil means the normal label font.
    var titleFont: Font?
    var leading: AnyView?
    let action: () -> Void

    init(
        theme: Theme,
        title: Text,
        detail: Text? = nil,
        selected: Bool,
        titleFont: Font? = nil,
        leading: AnyView? = nil,
        action: @escaping () -> Void
    ) {
        self.theme = theme
        self.title = title
        self.detail = detail
        self.selected = selected
        self.titleFont = titleFont
        self.leading = leading
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 16) {
                if let leading = leading {
                    leading
                }
                VStack(alignment: .leading, spacing: 4) {
                    titleText
                        .foregroundStyle(theme.textColor)
                    if let detail = detail {
                        detail
                            .font(ChromeFont.label(.subheadline))
                            .foregroundStyle(theme.mutedColor)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if selected {
                    SettingsSelectedMark(theme: theme)
                }
            }
            .padding(.vertical, 10)
            .fixedSize(horizontal: false, vertical: true)
        }
        .buttonStyle(SettingsRowButtonStyle(theme: theme))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// Bold when chosen. A specimen face gets the bold weight; the label face switches to its bold file.
    private var titleText: Text {
        if let titleFont = titleFont {
            return title.font(titleFont).fontWeight(selected ? .bold : .regular)
        }
        return title.font(ChromeFont.label(.body, bold: selected))
    }
}

/// A muted label on the left and a bold value on the right, read as one line: "On the page   1.65".
struct SettingsValueLine: View {
    let theme: Theme
    let title: Text
    let value: Text

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            title
                .font(ChromeFont.label(.subheadline))
                .foregroundStyle(theme.mutedColor)
                .frame(maxWidth: .infinity, alignment: .leading)
            value
                .font(ChromeFont.label(.subheadline, bold: true))
                .foregroundStyle(theme.textColor)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

/// A switch built from a Button: a check box and the word "On" or "Off". No sliding knob.
struct SettingsToggleRow: View {
    let theme: Theme
    let title: Text
    var detail: Text?
    let isOn: Bool
    let action: () -> Void

    init(theme: Theme, title: Text, detail: Text? = nil, isOn: Bool, action: @escaping () -> Void) {
        self.theme = theme
        self.title = title
        self.detail = detail
        self.isOn = isOn
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    title
                        .font(ChromeFont.label(.body, bold: true))
                        .foregroundStyle(theme.textColor)
                    if let detail = detail {
                        detail
                            .font(ChromeFont.label(.subheadline))
                            .foregroundStyle(theme.mutedColor)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 6) {
                    Image(systemName: isOn ? "checkmark.square" : "square")
                    if isOn {
                        Text("On")
                    } else {
                        Text("Off")
                    }
                }
                .font(ChromeFont.label(.footnote, bold: true))
                .foregroundStyle(theme.textColor)
                .accessibilityHidden(true)
            }
            .padding(.vertical, 10)
            .fixedSize(horizontal: false, vertical: true)
        }
        .buttonStyle(SettingsRowButtonStyle(theme: theme))
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(isOn ? Text("On") : Text("Off"))
    }
}

/// A title, an optional note, and a value with minus and plus buttons (44 pt each). The value is written out
/// as text. When the row is too narrow (large Dynamic Type) the controls drop below the title.
struct SettingsStepperRow: View {
    let theme: Theme
    let title: Text
    var note: Text?
    let value: Text
    let decreaseLabel: Text
    let increaseLabel: Text
    let canDecrease: Bool
    let canIncrease: Bool
    let onDecrease: () -> Void
    let onIncrease: () -> Void

    init(
        theme: Theme,
        title: Text,
        note: Text? = nil,
        value: Text,
        decreaseLabel: Text,
        increaseLabel: Text,
        canDecrease: Bool,
        canIncrease: Bool,
        onDecrease: @escaping () -> Void,
        onIncrease: @escaping () -> Void
    ) {
        self.theme = theme
        self.title = title
        self.note = note
        self.value = value
        self.decreaseLabel = decreaseLabel
        self.increaseLabel = increaseLabel
        self.canDecrease = canDecrease
        self.canIncrease = canIncrease
        self.onDecrease = onDecrease
        self.onIncrease = onIncrease
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 16) {
                labels
                    .frame(maxWidth: .infinity, alignment: .leading)
                controls
            }
            VStack(alignment: .leading, spacing: 12) {
                labels
                controls
            }
        }
        .padding(.vertical, 8)
    }

    private var labels: some View {
        VStack(alignment: .leading, spacing: 4) {
            title
                .font(ChromeFont.label(.body, bold: true))
                .foregroundStyle(theme.textColor)
            if let note = note {
                note
                    .font(ChromeFont.label(.subheadline))
                    .foregroundStyle(theme.mutedColor)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 8) {
            stepButton(symbol: "\u{2212}", label: decreaseLabel, enabled: canDecrease, action: onDecrease)
            value
                .font(ChromeFont.label(.title3, bold: true))
                .foregroundStyle(theme.textColor)
                .multilineTextAlignment(.center)
                .frame(minWidth: 64)
                .accessibilityLabel(title)
                .accessibilityValue(value)
            stepButton(symbol: "+", label: increaseLabel, enabled: canIncrease, action: onIncrease)
        }
    }

    private func stepButton(symbol: String, label: Text, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: symbol)
                .font(ChromeFont.label(.title3, bold: true))
                .foregroundStyle(theme.textColor)
                .frame(width: 44, height: 44)
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(theme.mutedColor, lineWidth: 1)
                )
        }
        .buttonStyle(SettingsRowButtonStyle(theme: theme, fillsWidth: false))
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

/// A short choice shown as a word with a rule under it when chosen: "Narrow 30", "Standard 45".
/// Chosen is shown by weight and the rule, and announced as selected.
struct SettingsPillButton: View {
    let theme: Theme
    let title: Text
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            title
                .font(ChromeFont.label(.subheadline, bold: selected))
                .foregroundStyle(theme.textColor)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(selected ? theme.textColor : Color.clear)
                        .frame(height: 2)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 6)
                }
        }
        .buttonStyle(SettingsRowButtonStyle(theme: theme, fillsWidth: false))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
