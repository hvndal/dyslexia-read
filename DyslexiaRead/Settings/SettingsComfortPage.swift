import SwiftUI
import DRCore

/// Comfort: the page colour, the way into the Comfort filter, and how bright, colourful and textured the app is.
@MainActor
struct SettingsComfortPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.drTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let settings = model.settings
        SettingsScaffold(preview: true) { _, _ in
            VStack(alignment: .leading, spacing: 0) {
                SectionTitle(LocalizedStringKey("Page color"))
                    .padding(.bottom, 8)
                ForEach(Theme.all) { option in
                    ChoiceRow(title: Text(option.localizedName), detail: Text(option.localizedBlurb),
                              selected: settings.themeId == option.id) {
                        model.settings.themeId = option.id
                    } lead: {
                        swatch(option)
                    }
                }
            }
            .settingsAnchor(.pageColor)

            LinkRow(title: Text("Comfort filter"),
                    detail: settings.comfortOn ? Text("On. A warmer, softer page") : Text("Off. A warmer, softer page")) {
                model.settingsPage = .comfortFilter
            }
            .settingsAnchor(.comfortLink)

            dimmer(settings)
                .settingsAnchor(.dimmer)

            OnOffRow(title: Text("Softer pictures"), detail: Text("Dims pictures a little on dark pages"),
                     isOn: settings.softPictures) {
                model.settings.softPictures.toggle()
            }
            .settingsAnchor(.softPictures)

            areaColors(settings)
                .settingsAnchor(.areaColors)

            paperGrain(settings)

            if #available(iOS 26.0, *) {
                OnOffRow(title: Text("Liquid Glass bars"),
                         detail: Text("Static, never animated. Turn off for a flat page."),
                         isOn: settings.glassChrome) {
                    model.settings.glassChrome.toggle()
                }
                .settingsAnchor(.glass)
            }
        }
    }

    /// The colours of one page: its paper, with "Aa" in its ink.
    private func swatch(_ option: Theme) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return Text(verbatim: "Aa")
            .font(ChromeFont.serifTitle(.title3))
            .foregroundStyle(option.textColor)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(width: 48, height: 48)
            .background(option.bgColor, in: shape)
            .overlay(shape.strokeBorder(theme.mutedColor, lineWidth: 1))
            .accessibilityHidden(true)
    }

    private func dimmer(_ settings: ReaderSettings) -> some View {
        let value = settings.dimmer
        let range = SettingsDimmer.range
        return VStack(alignment: .leading, spacing: 6) {
            StepRow(title: Text("Screen dimmer"),
                    value: value > 0 ? Text(value, format: .percent.precision(.fractionLength(0))) : Text("Off"),
                    canLess: SettingsStep.canDecrease(value, lower: range.lowerBound),
                    canMore: SettingsStep.canIncrease(value, upper: range.upperBound),
                    onLess: { model.settings.dimmer = SettingsDimmer.moved(value, by: -1) },
                    onMore: { model.settings.dimmer = SettingsDimmer.moved(value, by: 1) })
            SmallPrint(Text("A still, even shade over the whole app, so you can keep the phone's own brightness higher. Nothing moves or flickers."))
            SmallPrint(Text("If you often see double, lines swim, or you get headaches while reading, an eye exam can help."))
        }
    }

    private func areaColors(_ settings: ReaderSettings) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsGroupTitle(title: Text("Color for each area"),
                               detail: Text("Library, Listening and Study have their own"))
            WrapRow {
                ForEach(AreaColorStrength.allCases, id: \.self) { strength in
                    ChoicePill(title: name(strength), selected: settings.areaColors == strength,
                               fillsWidth: typeSize.isAccessibilitySize) {
                        model.settings.areaColors = strength
                    }
                }
            }
        }
    }

    private func name(_ strength: AreaColorStrength) -> Text {
        switch strength {
        case .full: return Text("Full")
        case .soft: return Text("Soft")
        case .off: return Text("Off")
        }
    }

    private func paperGrain(_ settings: ReaderSettings) -> some View {
        let range = ReaderSettings.grainOpacityRange
        let value = settings.grainOpacity
        return VStack(alignment: .leading, spacing: 6) {
            OnOffRow(title: Text("Paper grain"), detail: Text("A still, fine texture on the page"),
                     isOn: settings.grain) {
                model.settings.grain.toggle()
            }
            .settingsAnchor(.paperGrain)
            if settings.grain {
                StepRow(title: Text("Grain strength"),
                        value: Text(value, format: .percent.precision(.fractionLength(0))),
                        canLess: SettingsStep.canDecrease(value, lower: range.lowerBound),
                        canMore: SettingsStep.canIncrease(value, upper: range.upperBound),
                        onLess: { nudgeGrain(by: -1) },
                        onMore: { nudgeGrain(by: 1) })
                    .settingsAnchor(.grainStrength)
            }
            SmallPrint(Text("Studies have not tested static grain while reading, so treat it as an experiment."))
            if settings.comfortOn {
                SmallPrint(Text("While the comfort filter is on, it uses its own grain setting. This one comes back when you turn the filter off."))
            }
        }
    }

    private func nudgeGrain(by delta: Int) {
        let range = ReaderSettings.grainOpacityRange
        model.settings.grainOpacity = SettingsStep.moved(
            model.settings.grainOpacity, by: delta, perUnit: SettingsRanges.grainPerUnit,
            lower: range.lowerBound, upper: range.upperBound)
    }
}
