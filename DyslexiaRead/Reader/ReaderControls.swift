// ReaderControls.swift
// The reader's chrome in the "Nordic reader" style: a quiet top line (Back, document title in small muted
// serif, percent read) and one row of labelled controls along the bottom. Every control has a text label and
// is at least 44 x 44 pt. With Liquid Glass on, the bottom row is one static glass pill and the Back button a
// glass capsule (through `chromeGlass`, the app's one glass helper). With glass off, or Reduce Transparency
// on, they are flat: a hairline above the bar and plain text.
//
// The top line also holds the "Comfort" switch (CONTRACT-R3 section 2): one labelled button that says "Comfort on" or
// "Comfort off" with a check mark or an empty ring beside it (never colour alone) and flips the Comfort filter at once.
//
// Keys on a hardware keyboard: Right / Space / Page Down = next page, Left / Page Up = previous page,
// Down / J = ruler down, Up / K = ruler up, T = listen or pause, C = Comfort filter on or off,
// Command-comma = settings.
//
// The strip above the bottom bar keeps one fixed height (so no note ever moves the text). It holds one thing at a
// time: the Word card, the listening bar (with Back 5 s and, with Lagom Plus, the sleep timer), the "Where was I?"
// card, the rest reminder, a note, or the one-time hint. Anything taller than the strip grows UPWARD
// over the page from the strip's bottom edge, on an opaque surface, without changing any layout.
//
// Nothing here animates. The pressed look is an instant tint.
//
// App-target code: written for the iOS 17 SDK, unverified until macOS CI.

import SwiftUI
import DRCore

/// What the controls can do. ReaderView builds one from the view model and the app model.
struct ReaderActions {
    var back: () -> Void
    var previousPage: () -> Void
    var nextPage: () -> Void
    var lineUp: () -> Void
    var lineDown: () -> Void
    var toggleListening: () -> Void
    var openSettings: () -> Void
    /// Switches the Comfort filter on or off (or asks for Lagom Plus).
    var toggleComfort: () -> Void
    /// Labs: One word at a time. Only offered when the experiment is allowed.
    var openOneWord: () -> Void = {}
}

// MARK: - Button style

/// A plain labelled control: 44 pt minimum, instant pressed tint, a ring for keyboard focus.
struct ReaderControlStyle: ButtonStyle {
    let theme: Theme
    /// Label colour. The theme's text colour when nil.
    var tint: Color?

    func makeBody(configuration: Configuration) -> some View {
        ReaderControlBody(configuration: configuration, theme: theme, tint: tint)
    }
}

private struct ReaderControlBody: View {
    let configuration: ButtonStyleConfiguration
    let theme: Theme
    let tint: Color?

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous)
        configuration.label
            .foregroundStyle(tint ?? theme.textColor)
            .frame(minWidth: Metrics.minTarget, minHeight: Metrics.minTarget)
            .overlay {
                if isFocused {
                    shape.strokeBorder(theme.textColor, lineWidth: 2)
                }
            }
            .opacity(isEnabled ? (configuration.isPressed ? 0.55 : 1) : 0.4)
            .contentShape(Rectangle())
            .focusEffectDisabled()
    }
}

// MARK: - Top bar

struct ReaderTopBar: View {
    let theme: Theme
    /// `settings.glassChrome`
    let glass: Bool
    let title: String
    let percent: Int
    let margin: CGFloat
    /// The Comfort filter is on (`settings.comfortOn`).
    let comfortOn: Bool
    /// Labs' One word at a time is allowed and switched on: a labelled "One word" button is shown.
    var oneWordAvailable: Bool = false
    /// False until a page is on show (the One word button is there, but disabled, so the bar never changes shape).
    var hasPage: Bool = true
    let onBack: () -> Void
    let onToggleComfort: () -> Void
    var onOneWord: () -> Void = {}

    var body: some View {
        VStack(spacing: 0) {
            // One row when it fits. At very large text sizes the title and the percent drop to a second row.
            // The Comfort button is exactly as wide in both states, so flipping it never changes which row layout
            // is used (and so never changes the height of the bar, which would re-typeset the page).
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    backButton
                    titleBlock
                        .frame(minWidth: 64, idealWidth: 72, maxWidth: .infinity, alignment: .leading)
                    oneWordButton
                    comfortButton
                }
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 12) {
                        backButton
                        Spacer(minLength: 0)
                        oneWordButton
                        comfortButton
                    }
                    titleBlock
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, margin)
            .padding(.vertical, 4)
            if !glass {
                Hairline(theme: theme)
            }
        }
    }

    /// The document title in small muted serif, and the percent read under it.
    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: title)
                .font(ChromeFont.serifTitle(.footnote))
                .foregroundStyle(theme.mutedColor)
                .lineLimit(1)
                .truncationMode(.tail)
            Text(Double(percent) / 100, format: .percent)
                .font(ChromeFont.label(.caption))
                .foregroundStyle(theme.mutedColor)
                .monospacedDigit()
                .accessibilityLabel("\(percent) percent read")
        }
    }

    @ViewBuilder
    private var backButton: some View {
        let button = Button(action: onBack) {
            HStack(spacing: 6) {
                Image(systemName: "chevron.left")
                    .imageScale(.small)
                    .accessibilityHidden(true)
                Text("Back")
                    .font(ChromeFont.label(.body, bold: true))
                    .lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, glass ? 14 : 0)
            .frame(minHeight: Metrics.minTarget)
        }
        .buttonStyle(ReaderControlStyle(theme: theme, tint: glass ? nil : theme.accentColor))
        .accessibilityLabel("Back to library")

        if glass {
            button
                .chromeGlass(theme, enabled: true, in: Capsule())
                .fixedSize(horizontal: true, vertical: false)
        } else {
            button
                .fixedSize(horizontal: true, vertical: false)
        }
    }

    /// Labs: "One word", shown only while the experiment is allowed (a setting, so the bar never changes while reading).
    @ViewBuilder
    private var oneWordButton: some View {
        if oneWordAvailable {
            let button = Button(action: onOneWord) {
                Text("One word")
                    .font(ChromeFont.label(.body))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, glass ? 14 : 0)
                    .frame(minHeight: Metrics.minTarget)
            }
            .buttonStyle(ReaderControlStyle(theme: theme, tint: glass ? nil : theme.accentColor))
            .keyboardShortcut("o", modifiers: [])
            .disabled(!hasPage)
            .accessibilityLabel("One word at a time")
            .accessibilityHint("Shows the text one word at a time. A Labs experiment.")

            if glass {
                button
                    .chromeGlass(theme, enabled: true, in: Capsule())
                    .fixedSize(horizontal: true, vertical: false)
            } else {
                button
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
    }

    /// "Comfort on" with a check mark, "Comfort off" with an empty ring: the state is in the words and the shape of
    /// the glyph, not in a colour. Both labels are laid out (one of them hidden), so the button never changes size.
    @ViewBuilder
    private var comfortButton: some View {
        let button = Button(action: onToggleComfort) {
            ZStack {
                comfortLabel(on: comfortOn)
                comfortLabel(on: !comfortOn)
                    .hidden()
            }
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, glass ? 14 : 0)
            .frame(minHeight: Metrics.minTarget)
        }
        .buttonStyle(ReaderControlStyle(theme: theme, tint: glass ? nil : theme.accentColor))
        .keyboardShortcut("c", modifiers: [])
        .accessibilityLabel("Comfort filter")
        .accessibilityValue(comfortOn ? LocalizedStringKey("On") : LocalizedStringKey("Off"))
        .accessibilityHint("Turns a calmer page on or off")
        .accessibilityAddTraits(.isToggle)

        if glass {
            button
                .chromeGlass(theme, enabled: true, in: Capsule())
                .fixedSize(horizontal: true, vertical: false)
        } else {
            button
                .fixedSize(horizontal: true, vertical: false)
        }
    }

    private func comfortLabel(on: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: on ? "checkmark.circle.fill" : "circle")
                .imageScale(.small)
                .accessibilityHidden(true)
            (on ? Text("Comfort on") : Text("Comfort off"))
                .font(ChromeFont.label(.body, bold: on))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
    }
}

// MARK: - Bottom bar

struct ReaderBottomBar: View {
    let theme: Theme
    /// `settings.glassChrome`
    let glass: Bool
    let margin: CGFloat
    let isListening: Bool
    /// False when the ruler is off: the two line buttons would do nothing you can see.
    let rulerOn: Bool
    /// False until a page is on show.
    let hasPage: Bool
    let actions: ReaderActions

    private enum Control: CaseIterable, Hashable {
        case previous, lineUp, lineDown, listen, next, settings
    }

    private struct Spec {
        var symbol: String
        var title: Text
        var spoken: Text
        var key: KeyboardShortcut
        /// The other state's symbol and title (Listen / Pause). Laid out invisibly under the current ones, so
        /// the control is exactly as wide in both states and the bar never changes shape when it is pressed.
        var alternateSymbol: String? = nil
        var alternateTitle: Text? = nil
    }

    var body: some View {
        let row = ViewThatFits(in: .horizontal) {
            grid(columns: 6, fixedLabels: true)
            grid(columns: 3, fixedLabels: true)
            grid(columns: 2, fixedLabels: false)
        }
        if glass {
            row
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .chromeGlass(theme, enabled: true, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                .frame(maxWidth: 560)
                .padding(.horizontal, margin)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
        } else {
            VStack(spacing: 0) {
                Hairline(theme: theme)
                row
                    .frame(maxWidth: 560)
                    .padding(.horizontal, margin)
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity)
            }
            .background(theme.bgColor)
        }
    }

    private func grid(columns: Int, fixedLabels: Bool) -> some View {
        let all = Control.allCases
        let rows: [[Control]] = stride(from: 0, to: all.count, by: columns).map {
            Array(all[$0..<min($0 + columns, all.count)])
        }
        return VStack(spacing: 0) {
            ForEach(rows.indices, id: \.self) { r in
                if fixedLabels {
                    EqualColumnRow {
                        ForEach(rows[r], id: \.self) { control in
                            button(control, fixedLabel: true)
                        }
                    }
                } else {
                    HStack(spacing: 0) {
                        ForEach(rows[r], id: \.self) { control in
                            button(control, fixedLabel: false)
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
        }
    }

    private func button(_ control: Control, fixedLabel: Bool) -> some View {
        let spec = spec(for: control)
        return Button(action: action(for: control)) {
            VStack(spacing: 2) {
                ZStack {
                    Image(systemName: spec.symbol)
                        .imageScale(.large)
                        .accessibilityHidden(true)
                    if let other = spec.alternateSymbol {
                        Image(systemName: other)
                            .imageScale(.large)
                            .hidden()
                    }
                }
                ZStack {
                    spec.title
                        .font(ChromeFont.label(.caption, bold: control == .listen))
                        .multilineTextAlignment(.center)
                        .modifier(FixedLabel(horizontal: fixedLabel))
                    if let other = spec.alternateTitle {
                        other
                            .font(ChromeFont.label(.caption, bold: control == .listen))
                            .multilineTextAlignment(.center)
                            .modifier(FixedLabel(horizontal: fixedLabel))
                            .hidden()
                    }
                }
            }
            .padding(.horizontal, fixedLabel ? 2 : 4)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background {
                // Listen is the main control: a filled block in the accent colour. Static, no animation.
                if control == .listen {
                    RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous)
                        .fill(theme.accentColor)
                        .padding(.horizontal, 2)
                }
            }
        }
        .buttonStyle(ReaderControlStyle(theme: theme, tint: control == .listen ? theme.accentTextColor : nil))
        .keyboardShortcut(spec.key)
        .disabled(isDisabled(control))
        .accessibilityLabel(spec.spoken)
    }

    private func spec(for control: Control) -> Spec {
        switch control {
        case .previous:
            return Spec(symbol: "chevron.left", title: Text("Previous"), spoken: Text("Previous page"),
                        key: KeyboardShortcut(.leftArrow, modifiers: []))
        case .lineUp:
            return Spec(symbol: "chevron.up", title: Text("Line up"), spoken: Text("Previous line"),
                        key: KeyboardShortcut(.upArrow, modifiers: []))
        case .lineDown:
            return Spec(symbol: "chevron.down", title: Text("Line down"), spoken: Text("Next line"),
                        key: KeyboardShortcut(.downArrow, modifiers: []))
        case .listen:
            if isListening {
                return Spec(symbol: "pause", title: Text("Pause"), spoken: Text("Pause reading aloud"),
                            key: KeyboardShortcut("t", modifiers: []),
                            alternateSymbol: "speaker.wave.2", alternateTitle: Text("Listen"))
            }
            return Spec(symbol: "speaker.wave.2", title: Text("Listen"), spoken: Text("Read aloud"),
                        key: KeyboardShortcut("t", modifiers: []),
                        alternateSymbol: "pause", alternateTitle: Text("Pause"))
        case .next:
            return Spec(symbol: "chevron.right", title: Text("Next"), spoken: Text("Next page"),
                        key: KeyboardShortcut(.rightArrow, modifiers: []))
        case .settings:
            return Spec(symbol: "gearshape", title: Text("Settings"), spoken: Text("Settings"),
                        key: KeyboardShortcut(",", modifiers: .command))
        }
    }

    private func action(for control: Control) -> () -> Void {
        switch control {
        case .previous: return actions.previousPage
        case .lineUp: return actions.lineUp
        case .lineDown: return actions.lineDown
        case .listen: return actions.toggleListening
        case .next: return actions.nextPage
        case .settings: return actions.openSettings
        }
    }

    private func isDisabled(_ control: Control) -> Bool {
        switch control {
        case .previous, .next, .listen: return !hasPage
        case .lineUp, .lineDown: return !hasPage || !rulerOn
        case .settings: return false
        }
    }
}

/// Keeps a label on one line (so `ViewThatFits` can tell when a row is too wide), or lets it wrap.
private struct FixedLabel: ViewModifier {
    let horizontal: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if horizontal {
            content.fixedSize(horizontal: true, vertical: true)
        } else {
            content.fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Lays out buttons in equal-width columns while reporting `columns * widestIdealButton` as its
/// ideal width so `ViewThatFits` switches to fewer columns before any label overflows its slot.
private struct EqualColumnRow: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let maxW = sizes.map(\.width).max() ?? 0
        let maxH = sizes.map(\.height).max() ?? 0
        let idealW = maxW * CGFloat(subviews.count)
        let w = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? idealW
        return CGSize(width: w, height: maxH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        let colW = bounds.width / CGFloat(subviews.count)
        let childProposal = ProposedViewSize(width: colW, height: bounds.height)
        for (index, subview) in subviews.enumerated() {
            let x = bounds.minX + colW * CGFloat(index)
            subview.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading, proposal: childProposal)
        }
    }
}

// MARK: - Extra keys

/// Keys that have no visible button: Space and Page Down turn the page, Page Up turns it back, J and K move
/// the ruler. The buttons of the bottom bar carry the arrow keys and T.
struct ReaderKeyAliases: View {
    let actions: ReaderActions
    let rulerOn: Bool
    /// True with `ReaderStrip`, whose line buttons have no keys of their own because they are not always on show.
    var lineArrows = false
    /// Labs, one word at a time. nil when it is not available.
    var onOneWord: (() -> Void)?

    var body: some View {
        ZStack {
            alias(.space) { actions.nextPage() }
            alias(.pageDown) { actions.nextPage() }
            alias(.pageUp) { actions.previousPage() }
            if rulerOn {
                alias("j") { actions.lineDown() }
                alias("k") { actions.lineUp() }
                if lineArrows {
                    alias(.downArrow) { actions.lineDown() }
                    alias(.upArrow) { actions.lineUp() }
                }
            }
            if let onOneWord {
                alias("o", onOneWord)
            }
        }
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
    }

    private func alias(_ key: KeyEquivalent, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Color.clear }
            .keyboardShortcut(key, modifiers: [])
            .frame(width: 0, height: 0)
            .opacity(0)
    }
}

// MARK: - Listening strip

/// The strip between the page and the bottom bar. It always takes the same height, so a note or the sleep
/// button appearing never moves the text or changes the pages. It holds one thing at a time (the order is
/// `ListenStrip.content`): the Word card, the listening bar (with the sleep timer), the "sleep timer ended" note,
/// the "Eyes tired?" note, or the one-time "Press and hold a word to hear it" hint. Content taller than the strip
/// (the card, a two-line note) grows upward over the page from the strip's bottom edge on an opaque surface; it is
/// an overlay, so it never changes the layout. Nothing animates.
struct ListenStripView: View {
    let theme: Theme
    let margin: CGFloat
    let content: ListenStrip.Content
    /// The sleep timer in minutes, 0 = off.
    let sleepMinutes: Int
    /// "Where was I?": the last sentences read, while the recap card is on show.
    var recapText: String? = nil
    /// The rest reminder on show.
    var restPrompt: RestReminder.Prompt? = nil
    /// Whole minutes left while listening, nil when no count is running.
    let minutesLeft: Int?
    /// The word on the Word card (used while `content` is `.wordCard`).
    let card: WordCardState?
    /// How the card draws the word: the reader's font, spacing and size.
    let cardLook: WordCardLook
    let onSleepTimer: () -> Void
    let onListen: () -> Void
    let onDismissNudge: () -> Void
    let onDismissSleepNote: () -> Void
    let onSayAgain: () -> Void
    let onCloseCard: () -> Void
    let onDismissHint: () -> Void
    var onLookUp: () -> Void = {}
    var onBackFive: () -> Void = {}
    var onContinueRecap: () -> Void = {}
    var onRestDone: () -> Void = {}

    /// Room kept for the strip at all times.
    static let height: CGFloat = 52
    private let target: CGFloat = 44

    var body: some View {
        Color.clear
            .frame(height: Self.height)
            .overlay(alignment: .bottom) {
                inner
                    .frame(maxWidth: 560)
                    .padding(.horizontal, margin)
                    .fixedSize(horizontal: false, vertical: true)
            }
    }

    @ViewBuilder
    private var inner: some View {
        switch content {
        case .none:
            EmptyView()
        case .listening:
            listeningBar
        case .tiredNudge:
            note(Text("Eyes tired? Listen instead."), primary: Text("Listen"), primaryLabel: "Listen instead",
                 secondary: Text("Not now"), secondaryLabel: "Not now, keep reading",
                 onPrimary: onListen, onSecondary: onDismissNudge)
        case .sleepEnded:
            note(Text("Sleep timer ended. Listening stopped."), primary: Text("Listen again"),
                 primaryLabel: "Listen again", secondary: Text("Close"), secondaryLabel: "Close this note",
                 onPrimary: onListen, onSecondary: onDismissSleepNote)
        case .wordCard:
            if let card {
                WordCardView(theme: theme, state: card, look: cardLook, onSayAgain: onSayAgain, onLookUp: onLookUp,
                             onClose: onCloseCard)
            }
        case .wordHint:
            note(Text("Press and hold a word to hear it"), primary: Text("Got it"), primaryLabel: "Got it",
                 secondary: nil, secondaryLabel: nil,
                 onPrimary: onDismissHint, onSecondary: {})
        case .recap:
            if let recapText {
                RecapCardView(theme: theme, text: recapText, onContinue: onContinueRecap)
            }
        case .rest:
            switch restPrompt {
            case .longBreak:
                note(Text("You have read for a long time. A longer break may feel good."), primary: Text("Done"),
                     primaryLabel: "Done, keep reading", secondary: nil, secondaryLabel: nil,
                     onPrimary: onRestDone, onSecondary: {})
            case .lookAway:
                note(Text("Look up and away for 20 seconds"), primary: Text("Done"),
                     primaryLabel: "Done, keep reading", secondary: nil, secondaryLabel: nil,
                     onPrimary: onRestDone, onSecondary: {})
            case nil:
                EmptyView()
            }
        }
    }

    private var listeningBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                listeningLabel
                    .frame(maxWidth: .infinity, alignment: .leading)
                backFiveButton
                sleepButton
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 12) {
                    listeningLabel
                    Spacer(minLength: 0)
                    backFiveButton
                }
                HStack {
                    Spacer(minLength: 0)
                    sleepButton
                }
            }
            .padding(8)
            .background(theme.surfaceColor, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(theme.borderColor, lineWidth: 1))
        }
    }

    private var listeningLabel: some View {
        Text("Listening")
            .font(ChromeFont.label(.footnote))
            .foregroundStyle(theme.mutedColor)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }

    private var backFiveButton: some View {
        Button(action: onBackFive) {
            HStack(spacing: 4) {
                Image(systemName: "gobackward.5")
                    .accessibilityHidden(true)
                Text("Back 5 s")
                    .lineLimit(1)
            }
            .font(ChromeFont.label(.footnote, bold: true))
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 14)
            .frame(minHeight: target)
            .background(theme.surfaceColor, in: Capsule())
            .overlay(Capsule().strokeBorder(theme.borderColor, lineWidth: 1))
        }
        .buttonStyle(ReaderControlStyle(theme: theme))
        .fixedSize(horizontal: true, vertical: false)
        .keyboardShortcut("b", modifiers: [])
        .accessibilityLabel("Back 5 seconds")
        .accessibilityHint("Goes back a few words and carries on reading aloud.")
    }

    private var sleepButton: some View {
        Button(action: onSleepTimer) {
            sleepLabel
                .font(ChromeFont.label(.footnote, bold: true))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 14)
                .frame(minHeight: target)
                .background(theme.surfaceColor, in: Capsule())
                .overlay(Capsule().strokeBorder(theme.borderColor, lineWidth: 1))
        }
        .buttonStyle(ReaderControlStyle(theme: theme))
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel(sleepSpoken)
        .accessibilityHint("Changes the sleep timer.")
    }

    private var sleepLabel: Text {
        if let sleepLeft: Int = minutesLeft { return Text("Sleep in \(sleepLeft) min") }
        if sleepMinutes > 0 { return Text("Sleep in \(sleepMinutes) min") }
        return Text("Sleep timer off")
    }

    private var sleepSpoken: Text {
        if let sleepLeft: Int = minutesLeft { return Text("Sleep timer. \(sleepLeft) minutes left.") }
        if sleepMinutes > 0 { return Text("Sleep timer. \(sleepMinutes) minutes.") }
        return Text("Sleep timer is off.")
    }

    /// A message with one or two buttons. `secondary` is nil for a note with a single button.
    private func note(_ message: Text, primary: Text, primaryLabel: LocalizedStringKey,
                      secondary: Text?, secondaryLabel: LocalizedStringKey?,
                      onPrimary: @escaping () -> Void, onSecondary: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                message
                    .font(ChromeFont.label(.footnote))
                    .foregroundStyle(theme.textColor)
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(maxWidth: .infinity, alignment: .leading)
                noteButtons(primary, primaryLabel, secondary, secondaryLabel, onPrimary, onSecondary)
            }
            VStack(alignment: .leading, spacing: 0) {
                message
                    .font(ChromeFont.label(.footnote))
                    .foregroundStyle(theme.textColor)
                    .multilineTextAlignment(.leading)
                    .padding(.top, 8)
                HStack(spacing: 8) {
                    noteButtons(primary, primaryLabel, secondary, secondaryLabel, onPrimary, onSecondary)
                }
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .background(theme.surfaceColor, in: shape)
        .overlay(shape.strokeBorder(theme.borderColor, lineWidth: 1))
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func noteButtons(_ primary: Text, _ primaryLabel: LocalizedStringKey,
                             _ secondary: Text?, _ secondaryLabel: LocalizedStringKey?,
                             _ onPrimary: @escaping () -> Void, _ onSecondary: @escaping () -> Void) -> some View {
        Button(action: onPrimary) {
            primary
                .font(ChromeFont.label(.footnote, bold: true))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 12)
                .frame(minHeight: target)
                .background(theme.accentColor, in: Capsule())
        }
        .buttonStyle(ReaderControlStyle(theme: theme, tint: theme.accentTextColor))
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel(primaryLabel)
        if let secondary, let secondaryLabel {
            Button(action: onSecondary) {
                secondary
                    .font(ChromeFont.label(.footnote))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 10)
                    .frame(minHeight: target)
            }
            .buttonStyle(ReaderControlStyle(theme: theme))
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityLabel(secondaryLabel)
        }
    }
}

// MARK: - Where was I?

/// The calm "Where was I?" card (CONTRACT-R4 section 4): the last sentences read before the stop point, in the reader's
/// chrome type, and "Continue". It sits in the strip like the Word card (grows upward over the page on an opaque surface,
/// never changes the layout) and opens and closes instantly.
struct RecapCardView: View {
    let theme: Theme
    let text: String
    let onContinue: () -> Void

    private let target: CGFloat = 44

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        VStack(alignment: .leading, spacing: 8) {
            Text("Where was I?")
                .font(ChromeFont.serifTitle(.headline))
                .foregroundStyle(theme.textColor)
            Text(verbatim: text)
                .font(ChromeFont.label(.callout))
                .foregroundStyle(theme.mutedColor)
                .lineLimit(6)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: onContinue) {
                Text("Continue")
                    .font(ChromeFont.label(.footnote, bold: true))
                    .padding(.horizontal, 14)
                    .frame(minHeight: target)
                    .background(theme.accentColor, in: Capsule())
            }
            .buttonStyle(ReaderControlStyle(theme: theme, tint: theme.accentTextColor))
            .accessibilityLabel("Continue reading")
        }
        .padding(14)
        .background(theme.surfaceColor, in: shape)
        .overlay(shape.strokeBorder(theme.borderColor, lineWidth: 1))
        .contentShape(shape)
        .accessibilityElement(children: .contain)
    }
}

// MARK: - On-screen dimmer

/// The on-screen dimmer (CONTRACT-R4 section 2): one static scrim of `opacity` (0...0.6) over everything the app draws,
/// so the screen can be dimmer than the hardware brightness allows while the backlight stays higher. It takes no
/// touches, is hidden from VoiceOver and never animates. Its colour is the darker of the theme's ink and page (the ink on
/// light pages, the charcoal page on dark ones), so it comes from the theme and is never pure black.
/// RootView can draw the same view over the other screens; the reader draws its own (`ReaderView.drawsOwnDimmer`).
struct DimmerScrim: View {
    let theme: Theme
    let opacity: Double

    static func color(for theme: Theme) -> UInt32 {
        Contrast.luminance(theme.text) < Contrast.luminance(theme.bg) ? theme.text : theme.bg
    }

    var body: some View {
        if opacity > 0.001 {
            Rectangle()
                .fill(Color(hex: Self.color(for: theme)))
                .opacity(min(opacity, ReaderSettings.dimmerRange.upperBound))
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
