import SwiftUI
import DRCore

/// The Comfort filter: one switch for a saved set, and each part of the set. It never overwrites the person's own
/// settings; the page is drawn from `effective()`, so switching it off puts back what was there.
@MainActor
struct SettingsComfortFilterPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.drTheme) private var theme

    /// The way back after a reset.
    @State private var undo: SettingsUndo?

    var body: some View {
        let settings = model.settings
        let comfort = settings.comfort
        SettingsScaffold(preview: true) { _, _ in
            ScreenNote(Text("A calmer page: soft tint, a little dimmer, fine static grain, a gentle focus band. Some people find it easier on tired or light-sensitive eyes. Not a medical treatment."))

            OnOffRow(title: Text("Comfort filter"),
                     detail: Text("One tap turns the whole set on or off. Your own settings stay as they are."),
                     isOn: settings.comfortOn) {
                model.settings.comfortOn.toggle()
            }
            .settingsAnchor(.comfortSwitch)

            SettingsEvidence(text: Text("No study has tested this bundle while reading."))
            // Always there: a tint switches the filter on, and the row that was tapped has to stay where it is.
            SmallPrint(Text("These choices take effect once the filter is on."))

            tint(comfort)
                .settingsAnchor(.tint)
            if comfort.tint != .none {
                strength(comfort)
                    .settingsAnchor(.tintStrength)
            }

            pageDim(comfort, on: settings.theme)
                .settingsAnchor(.pageDim)

            OnOffRow(title: Text("Fine grain"), detail: Text("A fixed, very fine texture over the page. It never moves."),
                     isOn: comfort.grain) {
                model.settings.comfort.grain.toggle()
            }
            .settingsAnchor(.fineGrain)
            if comfort.grain {
                grain(comfort)
                    .settingsAnchor(.fineGrainStrength)
            }

            VStack(alignment: .leading, spacing: 6) {
                OnOffRow(title: Text("Gentle focus"),
                         detail: Text("Dims the lines around the one you are on while you read. It moves one line at a time, only when you tap or press a key."),
                         isOn: comfort.gentleFocus) {
                    model.settings.comfort.gentleFocus.toggle()
                }
                SmallPrint(Text("How strong it is can be set under Reading view."))
            }
            .settingsAnchor(.gentleFocus)

            lineSpacing(comfort)
                .settingsAnchor(.extraLineSpacing)

            reset(settings)
                .settingsAnchor(.resetComfort)
        }
    }

    /// One button: it resets, and right after that it puts back what was there.
    private func reset(_ settings: ReaderSettings) -> some View {
        let back = undo.flatMap { $0.fits(settings) ? $0 : nil }
        var fresh = settings
        fresh.comfort = ComfortFilter()
        fresh.sanitize()
        return AreaButton(back == nil ? Text("Reset the comfort filter") : Text("Put it back"),
                          symbol: back == nil ? "arrow.counterclockwise" : "arrow.uturn.backward",
                          kind: .line, fillsWidth: false) {
            if let back {
                model.settings = back.before
                undo = nil
            } else {
                let old = model.settings
                model.settings.comfort = ComfortFilter()
                undo = SettingsUndo(from: old, to: model.settings, open: nil)
            }
        }
        .disabled(back == nil && fresh == settings)
    }

    /// Dimming only exists for light pages. A dark page says so, instead of a control that is missing.
    @ViewBuilder
    private func pageDim(_ comfort: ComfortFilter, on page: Theme) -> some View {
        if ComfortRanges.offersDim(on: page) {
            dim(comfort, on: page)
        } else {
            RuledRow(title: Text("Dim the page"), detail: Text("Only for light pages. This one is dark already.")) {
                EmptyView()
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func tint(_ comfort: ComfortFilter) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsGroupTitle(title: Text("Tint"),
                               detail: Text("A faint wash of color over the page. Choose None to keep the page plain."))
                .padding(.bottom, 6)
            ForEach(ComfortTint.allCases, id: \.self) { tint in
                ChoiceRow(title: name(tint), selected: comfort.tint == tint) {
                    model.settings.comfort.tint = tint
                    // Picking a colour should show it at once.
                    if tint != .none { model.settings.comfortOn = true }
                } lead: {
                    swatch(tint)
                }
            }
        }
    }

    private func name(_ tint: ComfortTint) -> Text {
        switch tint {
        case .none: return Text("None")
        case .rose: return Text("Rose")
        case .amber: return Text("Amber")
        }
    }

    /// The tint itself, or an empty page-coloured square with a dash for "None". The row carries the name.
    private func swatch(_ tint: ComfortTint) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return ZStack {
            if tint == .none {
                shape.fill(theme.bgColor)
                Text(verbatim: "\u{2013}")
                    .font(ChromeFont.label(.title3, bold: true))
                    .foregroundStyle(theme.textColor)
            } else {
                shape.fill(Color(hex: tint.color))
            }
        }
        .frame(width: 44, height: 44)
        .overlay(shape.strokeBorder(theme.mutedColor, lineWidth: 1))
        .accessibilityHidden(true)
    }

    private func strength(_ comfort: ComfortFilter) -> some View {
        let range = ComfortRanges.tintStrength
        func nudge(_ delta: Int) {
            model.settings.comfort.tintStrength = SettingsStep.moved(
                comfort.tintStrength, by: delta, perUnit: ComfortRanges.tintStrengthPerUnit,
                lower: range.lowerBound, upper: range.upperBound)
        }
        return StepRow(title: Text("Tint strength"),
                       value: Text(comfort.tintStrength, format: .percent.precision(.fractionLength(0))),
                       canLess: SettingsStep.canDecrease(comfort.tintStrength, lower: range.lowerBound),
                       canMore: SettingsStep.canIncrease(comfort.tintStrength, upper: range.upperBound),
                       onLess: { nudge(-1) }, onMore: { nudge(1) })
    }

    private func dim(_ comfort: ComfortFilter, on page: Theme) -> some View {
        let range = ComfortRanges.dimRange(for: comfort, theme: page)
        func nudge(_ delta: Int) {
            model.settings.comfort.dim = SettingsStep.moved(
                comfort.dim, by: delta, perUnit: ComfortRanges.dimPerUnit,
                lower: range.lowerBound, upper: range.upperBound)
        }
        return StepRow(title: Text("Dim the page"),
                       value: Text(comfort.dim, format: .percent.precision(.fractionLength(0))),
                       canLess: SettingsStep.canDecrease(comfort.dim, lower: range.lowerBound),
                       canMore: SettingsStep.canIncrease(comfort.dim, upper: range.upperBound),
                       onLess: { nudge(-1) }, onMore: { nudge(1) })
    }

    private func grain(_ comfort: ComfortFilter) -> some View {
        let range = ComfortRanges.grainOpacity
        func nudge(_ delta: Int) {
            model.settings.comfort.grainOpacity = SettingsStep.moved(
                comfort.grainOpacity, by: delta, perUnit: ComfortRanges.grainPerUnit,
                lower: range.lowerBound, upper: range.upperBound)
        }
        return StepRow(title: Text("Grain strength"),
                       value: Text(comfort.grainOpacity, format: .percent.precision(.fractionLength(0))),
                       canLess: SettingsStep.canDecrease(comfort.grainOpacity, lower: range.lowerBound),
                       canMore: SettingsStep.canIncrease(comfort.grainOpacity, upper: range.upperBound),
                       onLess: { nudge(-1) }, onMore: { nudge(1) })
    }

    private func lineSpacing(_ comfort: ComfortFilter) -> some View {
        let range = ComfortRanges.extraLineHeight
        func nudge(_ delta: Int) {
            model.settings.comfort.extraLineHeight = SettingsStep.moved(
                comfort.extraLineHeight, by: delta, perUnit: ComfortRanges.extraLinePerUnit,
                lower: range.lowerBound, upper: range.upperBound)
        }
        return VStack(alignment: .leading, spacing: 6) {
            StepRow(title: Text("Extra line spacing"),
                    value: Text(comfort.extraLineHeight, format: .number.precision(.fractionLength(2))),
                    canLess: SettingsStep.canDecrease(comfort.extraLineHeight, lower: range.lowerBound),
                    canMore: SettingsStep.canIncrease(comfort.extraLineHeight, upper: range.upperBound),
                    onLess: { nudge(-1) }, onMore: { nudge(1) })
            SmallPrint(Text("Added to your line height while the filter is on."))
        }
    }
}
