import SwiftUI
import DRCore

// Round 4 Settings controls (docs/CONTRACT-R4.md): spacing density cards and paragraph spacing, the Eye comfort
// section (dimmer, rest reminder, eye-exam note), the listening highlight choice, "Where was I?", and Labs.
//
// Same rules as the rest of Settings: plain Buttons only (no system Toggle, Picker or Stepper), a chosen state is a
// check mark plus a word, colours only from a Theme, every target at least 44 pt, nothing animates. Copy never names
// a condition. Labs never says "Bionic" (a trademark): the feature is "Bold word starts".
//
// The ReaderSettings fields these views read and write go through SettingsR4Fields.swift, so a renamed DRCore field
// is a one-file fix. Written without a compiler on this machine: unverified until macOS CI.

// MARK: - Names

extension SpacingDensity {
    /// The density's name in the device language.
    var settingsName: Text {
        switch self {
        case .compact: return Text("Compact")
        case .open: return Text("Open")
        case .relaxed: return Text("Relaxed")
        }
    }

    var settingsDetail: Text {
        switch self {
        case .compact: return Text("Close-set letters and lines. Fits the most on a page.")
        case .open: return Text("A little more room between letters, lines and paragraphs.")
        case .relaxed: return Text("The most room. Where Lagom starts.")
        }
    }
}

extension HighlightMode {
    var settingsName: Text {
        switch self {
        case .sentenceAndWord: return Text("Sentence and word")
        case .word: return Text("Word")
        case .sentence: return Text("Sentence")
        case .off: return Text("Off")
        }
    }

    var settingsDetail: Text {
        switch self {
        case .sentenceAndWord: return Text("A soft band under the sentence, and a steady mark on the word being said.")
        case .word: return Text("Only the word being said.")
        case .sentence: return Text("Only the sentence being said.")
        case .off: return Text("No highlight. Just listen.")
        }
    }
}

// MARK: - Spacing density and paragraph spacing

/// Three density cards, then the fine controls the caller adds (letter spacing, paragraph spacing, line height).
@MainActor
struct SettingsDensityCards: View {
    let model: AppModel
    let theme: Theme

    var body: some View {
        let current = SettingsDensityMatch.current(model.settings)
        VStack(alignment: .leading, spacing: 8) {
            ForEach(SpacingDensity.allCases, id: \.self) { density in
                card(density, selected: current == density)
            }
            if current == nil {
                SettingsNote(theme: theme, text: Text("Your own spacing. Pick a card to start again from one of these."))
                    .padding(.top, 4)
            }
        }
    }

    private func card(_ density: SpacingDensity, selected: Bool) -> some View {
        Button {
            var next = model.settings
            next.applySettingsDensity(density)
            model.settings = next
        } label: {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    density.settingsName
                        .font(ChromeFont.label(.body, bold: true))
                        .foregroundStyle(theme.textColor)
                    density.settingsDetail
                        .font(ChromeFont.label(.subheadline))
                        .foregroundStyle(theme.mutedColor)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if selected {
                    SettingsSelectedMark(theme: theme)
                }
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(ThemedButtonStyle(theme, kind: .card))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Space between paragraphs, in line heights: 0.5 to 2.0 in steps of 0.1.
@MainActor
struct SettingsParagraphStepper: View {
    let model: AppModel
    let theme: Theme

    var body: some View {
        let value = model.settings.paragraphSpacing
        let range = SettingsParagraph.range
        SettingsStepperRow(
            theme: theme,
            title: Text("Space between paragraphs"),
            note: Text("Measured in lines. 1.0 leaves one empty line between paragraphs."),
            value: Text(value, format: .number.precision(.fractionLength(1))),
            decreaseLabel: Text("Less space between paragraphs"),
            increaseLabel: Text("More space between paragraphs"),
            canDecrease: SettingsStep.canDecrease(value, lower: range.lowerBound),
            canIncrease: SettingsStep.canIncrease(value, upper: range.upperBound),
            onDecrease: { model.settings.paragraphSpacing = SettingsParagraph.moved(value, by: -1) },
            onIncrease: { model.settings.paragraphSpacing = SettingsParagraph.moved(value, by: 1) }
        )
    }
}

// MARK: - Eye comfort

@MainActor
struct SettingsEyeComfortSection: View {
    let model: AppModel
    let theme: Theme

    private var settings: ReaderSettings { model.settings }

    var body: some View {
        SettingsSection(theme: theme, title: Text("Eye comfort")) {
            VStack(alignment: .leading, spacing: 0) {
                dimmerStepper
                Hairline(theme: theme)
                restRow
                SettingsNote(
                    theme: theme,
                    text: Text("If you often see double, lines swim, or you get headaches while reading, an eye exam can help.")
                )
                .padding(.top, 16)
            }
        }
    }

    private var dimmerStepper: some View {
        let value = settings.dimmer
        let range = SettingsDimmer.range
        return SettingsStepperRow(
            theme: theme,
            title: Text("Screen dimmer"),
            note: Text("A still, even shade over the whole app, so you can keep the phone's own brightness higher. Nothing moves or flickers."),
            value: Text(value, format: .percent.precision(.fractionLength(0))),
            decreaseLabel: Text("Lighter screen"),
            increaseLabel: Text("Darker screen"),
            canDecrease: SettingsStep.canDecrease(value, lower: range.lowerBound),
            canIncrease: SettingsStep.canIncrease(value, upper: range.upperBound),
            onDecrease: { model.settings.dimmer = SettingsDimmer.moved(value, by: -1) },
            onIncrease: { model.settings.dimmer = SettingsDimmer.moved(value, by: 1) }
        )
    }

    private var restRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            SettingsToggleRow(
                theme: theme,
                title: Text("Rest reminder"),
                detail: Text("After 20 minutes of reading, at the next page turn, a quiet line suggests looking up and away for 20 seconds. After 45 minutes it suggests a longer break. Never in the middle of a sentence."),
                isOn: settings.settingsRestReminder
            ) {
                SettingsPlusGate.toggle(isOn: settings.settingsRestReminder, .restReminder, ask: .restReminder, model: model) {
                    model.settings.settingsRestReminder.toggle()
                }
            }
            SettingsPlusNote(theme: theme, text: Text("The rest reminder is part of Lagom Plus."))
                .padding(.bottom, 8)
        }
    }
}

// MARK: - Highlight while listening

@MainActor
struct SettingsHighlightGroup: View {
    let model: AppModel
    let theme: Theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSubheading(
                theme: theme,
                title: Text("Highlight while listening"),
                note: Text("Steady marks that follow the voice. They never flash.")
            )
            SettingsList(theme: theme, data: HighlightMode.allCases) { mode in
                SettingsChoiceRow(
                    theme: theme,
                    title: mode.settingsName,
                    detail: mode.settingsDetail,
                    selected: model.settings.highlightMode == mode
                ) {
                    model.settings.highlightMode = mode
                }
            }
        }
    }
}

// MARK: - Where was I?

@MainActor
struct SettingsRecapSection: View {
    let model: AppModel
    let theme: Theme

    var body: some View {
        SettingsSection(theme: theme, title: Text("Where was I?")) {
            SettingsToggleRow(
                theme: theme,
                title: Text("Show where I left off"),
                detail: Text("When you come back to a text after 15 minutes or more, a calm card shows the last two sentences you read, with a Continue button."),
                isOn: model.settings.settingsRecap
            ) {
                model.settings.settingsRecap.toggle()
            }
        }
    }
}

// MARK: - Labs

/// The opt-in experiments. Static grain (an older Lab extra) stays here; the Round 4 experiments are switched off and
/// paused while the Comfort filter is on, and each one carries an honest line about the evidence.
@MainActor
struct SettingsLabsSection: View {
    let model: AppModel
    let theme: Theme

    private var settings: ReaderSettings { model.settings }
    private var available: Bool { SettingsLabs.available(comfortOn: settings.comfortOn) }

    var body: some View {
        SettingsSection(
            theme: theme,
            title: Text("Labs"),
            note: Text("Experiments you can try. All are off unless you turn them on.")
        ) {
            VStack(alignment: .leading, spacing: 0) {
                grainBlock
                Hairline(theme: theme)
                    .padding(.top, 8)
                SettingsPlusNote(theme: theme, text: Text("The experiments below are part of Lagom Plus."))
                    .padding(.top, 16)
                if !available {
                    SettingsNote(
                        theme: theme,
                        text: Text("Paused while the comfort filter is on, so the two never change the page at once. Turn the filter off to use them.")
                    )
                    .padding(.top, 8)
                }
                oneWordBlock
                    .padding(.top, 8)
                Hairline(theme: theme)
                boldStartsBlock
            }
        }
    }

    // MARK: Static grain (older Lab extra)

    private var grainBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            evidenceLine(Text("Studies have not tested static grain while reading, so treat it as an experiment."))
                .padding(.bottom, 8)
            SettingsToggleRow(
                theme: theme,
                title: Text("Static grain"),
                detail: Text("A fixed, very fine texture over the page. It never moves."),
                isOn: settings.grain
            ) {
                model.settings.grain.toggle()
            }
            if settings.grain {
                Hairline(theme: theme)
                grainStepper
            }
            if settings.comfortOn {
                SettingsNote(
                    theme: theme,
                    text: Text("While the comfort filter is on, it uses its own grain setting. This one comes back when you turn the filter off.")
                )
                .padding(.top, 8)
            }
        }
    }

    private var grainStepper: some View {
        let range = ReaderSettings.grainOpacityRange
        let value = settings.grainOpacity
        return SettingsStepperRow(
            theme: theme,
            title: Text("Grain strength"),
            value: Text(value, format: .percent.precision(.fractionLength(0))),
            decreaseLabel: Text("Weaker grain"),
            increaseLabel: Text("Stronger grain"),
            canDecrease: SettingsStep.canDecrease(value, lower: range.lowerBound),
            canIncrease: SettingsStep.canIncrease(value, upper: range.upperBound),
            onDecrease: {
                model.settings.grainOpacity = SettingsStep.moved(
                    value, by: -1, perUnit: SettingsRanges.grainPerUnit,
                    lower: range.lowerBound, upper: range.upperBound)
            },
            onIncrease: {
                model.settings.grainOpacity = SettingsStep.moved(
                    value, by: 1, perUnit: SettingsRanges.grainPerUnit,
                    lower: range.lowerBound, upper: range.upperBound)
            }
        )
    }

    // MARK: One word at a time

    private var oneWordBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsToggleRow(
                theme: theme,
                title: Text("One word at a time"),
                detail: Text("Shows one word in the middle of the screen at a steady pace, with short holds after commas and periods. Back sentence and Pause buttons, no flashing beyond the change of word, and a pause every 10 minutes."),
                isOn: settings.settingsOneWord && available
            ) {
                SettingsPlusGate.toggle(isOn: settings.settingsOneWord, .labs, ask: .labs, model: model) {
                    model.settings.settingsOneWord.toggle()
                }
            }
            .disabled(!available)
            evidenceLine(Text("One small 2025 study (Moussaoui) tried this as a focus aid. Other studies found that seeing one word at a time can lower understanding, so it is never the default."))
                .padding(.bottom, 8)
            if settings.settingsOneWord && available {
                Hairline(theme: theme)
                oneWordSpeedStepper
            }
        }
    }

    private var oneWordSpeedStepper: some View {
        let wpm = settings.settingsOneWordWPM
        return SettingsStepperRow(
            theme: theme,
            title: Text("Pace"),
            note: Text("Words a minute. 220 is a calm start."),
            value: Text(wpm, format: .number),
            decreaseLabel: Text("Slower pace"),
            increaseLabel: Text("Faster pace"),
            canDecrease: SettingsOneWordSpeed.canDecrease(wpm),
            canIncrease: SettingsOneWordSpeed.canIncrease(wpm),
            onDecrease: { model.settings.settingsOneWordWPM = SettingsOneWordSpeed.moved(wpm, by: -1) },
            onIncrease: { model.settings.settingsOneWordWPM = SettingsOneWordSpeed.moved(wpm, by: 1) }
        )
        .disabled(!available)
    }

    // MARK: Bold word starts

    private var boldStartsBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsToggleRow(
                theme: theme,
                title: Text("Bold word starts"),
                detail: Text("The first part of each longer word is set a little bolder."),
                isOn: settings.settingsBoldStarts && available
            ) {
                SettingsPlusGate.toggle(isOn: settings.settingsBoldStarts, .labs, ask: .labs, model: model) {
                    model.settings.settingsBoldStarts.toggle()
                }
            }
            .disabled(!available)
            evidenceLine(Text("No study shows this helps; try it if you like it."))
                .padding(.bottom, 8)
        }
    }

    // MARK: Pieces

    private func evidenceLine(_ text: Text) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            SettingsBadge(theme: theme, text: Text("Experimental"))
            text
                .font(ChromeFont.label(.subheadline))
                .foregroundStyle(theme.mutedColor)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
