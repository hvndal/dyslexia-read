import SwiftUI
import DRCore

/// Text: the font, its size, and the room around letters, lines and paragraphs.
@MainActor
struct SettingsTextPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.drTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let settings = model.settings
        SettingsScaffold(preview: true) { column, screen in
            LinkRow(title: Text("Font"), detail: Text(ReaderFont.byId(settings.fontId).localizedName)) {
                model.settingsPage = .fonts
            }
            .settingsAnchor(.font)

            StepRow(title: Text("Text size"), value: Text("\(settings.sizePt) points"),
                    canLess: settings.sizePt > Typo.sizePt.lowerBound,
                    canMore: settings.sizePt < Typo.sizePt.upperBound,
                    onLess: { model.settings.sizePt -= 1 },
                    onMore: { model.settings.sizePt += 1 })
                .settingsAnchor(.textSize)

            density(settings)
                .settingsAnchor(.spacing)

            letterSpacing(settings)
                .settingsAnchor(.letterSpacing)

            lineHeight(settings)
                .settingsAnchor(.lineHeight)

            lineLength(settings, screen: screen)
                .settingsAnchor(.lineLength)

            paragraphSpacing(settings)
                .settingsAnchor(.paragraphSpacing)

            accents(settings, width: column)
        }
    }

    private func density(_ settings: ReaderSettings) -> some View {
        let current = SettingsDensityMatch.current(settings)
        return VStack(alignment: .leading, spacing: 8) {
            SettingsGroupTitle(title: Text("Spacing"), detail: Text("Pick a starting point, then fine-tune it below."))
            WrapRow {
                ForEach(SpacingDensity.allCases, id: \.self) { density in
                    ChoicePill(title: name(density), selected: current == density, fillsWidth: typeSize.isAccessibilitySize) {
                        var next = model.settings
                        next.applySettingsDensity(density)
                        model.settings = next
                    }
                }
            }
            if let current {
                SmallPrint(detail(current))
            } else {
                SmallPrint(Text("Your own spacing. Pick one of these to start again."))
            }
        }
    }

    private func name(_ density: SpacingDensity) -> Text {
        switch density {
        case .compact: return Text("Compact")
        case .open: return Text("Open")
        case .relaxed: return Text("Relaxed")
        }
    }

    private func detail(_ density: SpacingDensity) -> Text {
        switch density {
        case .compact: return Text("Close-set letters and lines. Fits the most on a page.")
        case .open: return Text("A little more room between letters, lines and paragraphs.")
        case .relaxed: return Text("The most room. Where Lagom starts.")
        }
    }

    private func letterSpacing(_ settings: ReaderSettings) -> some View {
        let value = settings.letterEm
        func nudge(_ delta: Int) {
            model.settings.letterEm = SettingsStep.moved(
                value, by: delta, perUnit: SettingsRanges.letterPerUnit,
                lower: Typo.letterEm.lowerBound, upper: Typo.letterEm.upperBound)
        }
        return VStack(alignment: .leading, spacing: 6) {
            StepRow(title: Text("Letter spacing"),
                    value: Text(value, format: .percent.precision(.fractionLength(0))),
                    canLess: SettingsStep.canDecrease(value, lower: Typo.letterEm.lowerBound),
                    canMore: SettingsStep.canIncrease(value, upper: Typo.letterEm.upperBound),
                    onLess: { nudge(-1) }, onMore: { nudge(1) })
            SmallPrint(Text("Gaps between words widen with it, so words stay easy to tell apart."))
        }
    }

    /// What the page really uses can be more than the number set here: the Comfort filter adds a little, and
    /// accented text has a floor so marks never touch the line above.
    private func lineHeight(_ settings: ReaderSettings) -> some View {
        let value = settings.lineHeight
        let language = AppLanguage.code
        let onPage = SettingsAccent.lineHeight(settings: settings, language: language)
        let reasons = SettingsAccent.reasons(settings: settings, language: language)
        func nudge(_ delta: Int) {
            model.settings.lineHeight = SettingsStep.moved(
                value, by: delta, perUnit: SettingsRanges.lineHeightPerUnit,
                lower: Typo.lineHeight.lowerBound, upper: Typo.lineHeight.upperBound)
        }
        return VStack(alignment: .leading, spacing: 6) {
            StepRow(title: Text("Space between lines"),
                    value: Text(value, format: .number.precision(.fractionLength(2))),
                    canLess: SettingsStep.canDecrease(value, lower: Typo.lineHeight.lowerBound),
                    canMore: SettingsStep.canIncrease(value, upper: Typo.lineHeight.upperBound),
                    onLess: { nudge(-1) }, onMore: { nudge(1) })
            if reasons.any {
                SmallPrint(Text("On the page: \(onPage, format: .number.precision(.fractionLength(2)))"))
                if reasons.comfort {
                    SmallPrint(Text("The comfort filter adds a little space between lines while it is on."))
                }
                if reasons.accents {
                    SmallPrint(Text("Text in your language needs a little more room between lines, so accents never touch the line above."))
                }
            }
        }
    }

    private func lineLength(_ settings: ReaderSettings, screen: CGFloat) -> some View {
        // The reader's own measurement, so this number matches what the page really shows.
        let metrics = ReaderTypesetter.metrics(settings: settings, availableWidth: screen)
        return VStack(alignment: .leading, spacing: 8) {
            StepRow(title: Text("Line length"), value: Text("\(settings.cpl) characters on a line"),
                    canLess: LineLengthStep.canGoDown(settings.cpl),
                    canMore: LineLengthStep.canGoUp(settings.cpl),
                    divider: false,
                    onLess: { model.settings.cpl = LineLengthStep.down(settings.cpl) },
                    onMore: { model.settings.cpl = LineLengthStep.up(settings.cpl) })
            WrapRow {
                ChoicePill(title: Text("Narrow \(LineLengthStep.narrow)"),
                           selected: settings.cpl == LineLengthStep.narrow, fillsWidth: typeSize.isAccessibilitySize) {
                    model.settings.cpl = LineLengthStep.narrow
                }
                ChoicePill(title: Text("Standard \(LineLengthStep.standard)"),
                           selected: settings.cpl == LineLengthStep.standard, fillsWidth: typeSize.isAccessibilitySize) {
                    model.settings.cpl = LineLengthStep.standard
                }
            }
            SmallPrint(Text("Shorter lines are easier to follow. About 45 is a good start."))
            SmallPrint(Text("About \(metrics.measuredCpl) characters per line on this device"))
            if metrics.clamped {
                SmallPrint(Text("This screen is narrower than that setting, so lines are a little shorter."))
            }
        }
    }

    private func paragraphSpacing(_ settings: ReaderSettings) -> some View {
        let value = settings.paragraphSpacing
        let range = SettingsParagraph.range
        return VStack(alignment: .leading, spacing: 6) {
            StepRow(title: Text("Space between paragraphs"),
                    value: Text(value, format: .number.precision(.fractionLength(1))),
                    canLess: SettingsStep.canDecrease(value, lower: range.lowerBound),
                    canMore: SettingsStep.canIncrease(value, upper: range.upperBound),
                    onLess: { model.settings.paragraphSpacing = SettingsParagraph.moved(value, by: -1) },
                    onMore: { model.settings.paragraphSpacing = SettingsParagraph.moved(value, by: 1) })
            SmallPrint(Text("Measured in lines. 1.0 leaves one empty line between paragraphs."))
        }
    }

    /// A sentence with accents, set with the line height the reader would use for it.
    private func accents(_ settings: ReaderSettings, width: CGFloat) -> some View {
        let sample = SettingsPreviewSample.accents
        let page = settings.effectiveTheme
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return VStack(alignment: .leading, spacing: 8) {
            SettingsGroupTitle(title: Text("With accents"),
                               detail: Text("Accented letters get a little more room between lines, so the marks never touch the line above."))
            SettingsSampleText(text: sample.text, settings: settings, fontId: settings.fontId,
                               language: sample.language, availableWidth: width - 32, maxLines: 4, label: sample.text)
                .padding(16)
                .frame(maxWidth: .infinity)
                .background(shape.fill(page.bgColor))
                .overlay(shape.strokeBorder(theme.borderColor, lineWidth: 1))
        }
    }
}
