import SwiftUI
import DRCore

// The "Comfort filter" section of Settings (docs/CONTRACT-R3.md section 2).
//
// One button row switches the whole saved bundle on or off at once. The bundle is a soft tint, a little
// dimming (light pages only), fine static grain, a gentle focus band and a little extra line spacing. Each part
// has its own control below the switch. The bundle never overwrites the reader's own settings: it is drawn
// from `settings.effective()` and `settings.effectiveTheme`, so switching it off puts back exactly what was there.
//
// Rules kept here, as everywhere in Settings: plain Buttons only (no system Toggle, Picker or Stepper), a chosen
// state is a check mark plus a word ("On", "Selected"), colours come from a Theme or from DRCore's tint colour,
// every target is at least 44 pt, nothing animates.
//
// The page you see changes instantly: the live preview at the top of Settings, a short sample under the last
// control here (so a change in line spacing shows without scrolling back up) and this screen's own colours are all
// drawn from `effectiveTheme`. The controls are always shown, so the set can be prepared before it is switched on;
// while the filter is off, one line says the choices take effect once it is on (and nothing on the page changes
// until then, because the page is drawn from `effectiveTheme`). Two conditions are the only ones: the dim control is
// for light pages only, and the strength control appears once a tint other than None is chosen.
//
// Symbols relied on (DRCore, core4): ComfortTint (none, rose, amber; `color`), ComfortFilter (tint, tintStrength,
// dim, grain, grainOpacity, gentleFocus, extraLineHeight, `init()`), ReaderSettings.comfortOn, .comfort,
// .effectiveTheme. Written without a compiler on this machine: unverified until macOS CI.

extension ComfortTint {
    /// The tint's name in the device language. Plain words, shown next to a swatch.
    var settingsName: Text {
        switch self {
        case .none: return Text("None")
        case .rose: return Text("Rose")
        case .amber: return Text("Amber")
        }
    }
}

/// The colour of one tint choice: a rounded square filled with the tint, or an empty page-coloured square with
/// a dash for "None". Hidden from VoiceOver, because the row carries the name.
struct SettingsTintSwatch: View {
    let theme: Theme
    let tint: ComfortTint

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10)
        ZStack {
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
}

@MainActor
struct SettingsComfortSection: View {
    let model: AppModel
    /// Width in points of the text column (what the Settings screen gives its samples).
    let width: CGFloat

    init(model: AppModel, width: CGFloat) {
        self.model = model
        self.width = width
    }

    private var settings: ReaderSettings { model.settings }
    /// The page as the reader draws it. Chrome on this screen uses it too.
    private var theme: Theme { settings.effectiveTheme }
    private var comfort: ComfortFilter { settings.comfort }

    var body: some View {
        SettingsSection(
            theme: theme,
            title: Text("Comfort filter"),
            note: Text("A calmer page: soft tint, a little dimmer, fine static grain, a gentle focus band. Some people find it easier on tired or light-sensitive eyes. Not a medical treatment.")
        ) {
            VStack(alignment: .leading, spacing: 0) {
                SettingsToggleRow(
                    theme: theme,
                    title: Text("Comfort filter"),
                    detail: Text("One tap turns the whole set on or off. Your own settings stay as they are."),
                    isOn: settings.comfortOn
                ) {
                    // Same rule as the reader's Comfort button: switching on needs Plus, switching off is always free.
                    let allowed = Entitlement.isAllowed(.comfortFilter, isPlus: PurchaseManager.shared.isPlus)
                    switch ReaderFeatures.comfortTap(comfortOn: model.settings.comfortOn, allowed: allowed) {
                    case .toggle:
                        model.settings.comfortOn.toggle()
                    case .askForPlus:
                        model.showPlus(.comfortFilter) { model.settings.comfortOn = true }
                    }
                }
                evidenceRow
                    .padding(.top, 8)
                SettingsPlusNote(theme: theme, text: Text("The Comfort filter is part of Lagom Plus."))
                    .padding(.top, 8)
                if !settings.comfortOn {
                    SettingsNote(
                        theme: theme,
                        text: Text("These choices take effect once the filter is on.")
                    )
                    .padding(.top, 8)
                }
                controls
            }
        }
    }

    // MARK: Plus

    /// Without Plus the filter cannot be on, so changing a part of it would show nothing. Ask for Plus instead.
    private func edit(_ change: @escaping () -> Void) {
        if model.settings.comfortOn || SettingsPlusGate.allows(.comfortFilter) {
            change()
        } else {
            model.showPlus(.comfortFilter) {
                model.settings.comfortOn = true
                change()
            }
        }
    }

    // MARK: Evidence

    private var evidenceRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            SettingsBadge(theme: theme, text: Text("Experimental"))
            Text("No study has tested this bundle while reading.")
                .font(ChromeFont.label(.subheadline))
                .foregroundStyle(theme.mutedColor)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: Controls (always shown)

    private var controls: some View {
        VStack(alignment: .leading, spacing: 0) {
            tintBlock
            dimBlock
            Hairline(theme: theme)
                .padding(.top, 8)
            grainGroup
            Hairline(theme: theme)
            focusRow
            Hairline(theme: theme)
            VStack(alignment: .leading, spacing: 0) {
                lineSpacingStepper
                sampleBlock
            }
            resetButton
                .padding(.top, 16)
        }
        .padding(.top, 24)
    }

    /// A short sample under the last control, set the way the reader would set it with the filter as it is now.
    private var sampleBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSubheading(theme: theme, title: Text("Live preview"))
            SettingsSampleText(
                text: SettingsPreviewSample.plain.text,
                settings: settings,
                fontId: settings.fontId,
                language: SettingsPreviewSample.plain.language,
                availableWidth: width,
                maxLines: 3,
                label: SettingsPreviewSample.plain.text
            )
        }
        .padding(.top, 16)
    }

    /// The tint choice, and its strength once a tint is chosen.
    private var tintBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            tintGroup
            if comfort.tint != .none {
                strengthStepper
                    .padding(.top, 8)
            }
        }
    }

    /// Dimming only exists for light pages, so a dark page shows nothing here.
    @ViewBuilder
    private var dimBlock: some View {
        if ComfortRanges.offersDim(on: settings.theme) {
            VStack(alignment: .leading, spacing: 0) {
                Hairline(theme: theme)
                    .padding(.top, 8)
                dimStepper
            }
        }
    }

    // MARK: Tint

    private var tintGroup: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSubheading(
                theme: theme,
                title: Text("Tint"),
                note: Text("A faint wash of color over the page. Choose None to keep the page plain.")
            )
            SettingsList(theme: theme, data: ComfortTint.allCases) { tint in
                SettingsChoiceRow(
                    theme: theme,
                    title: tint.settingsName,
                    selected: comfort.tint == tint,
                    leading: AnyView(SettingsTintSwatch(theme: theme, tint: tint))
                ) {
                    edit {
                        model.settings.comfort.tint = tint
                        // Picking a colour should show it at once.
                        if tint != .none { model.settings.comfortOn = true }
                    }
                }
            }
        }
    }

    private var strengthStepper: some View {
        let range = ComfortRanges.tintStrength
        return SettingsStepperRow(
            theme: theme,
            title: Text("Tint strength"),
            note: Text("How much of the tint shows on the page."),
            value: Text(comfort.tintStrength, format: .percent.precision(.fractionLength(0))),
            decreaseLabel: Text("Weaker tint"),
            increaseLabel: Text("Stronger tint"),
            canDecrease: SettingsStep.canDecrease(comfort.tintStrength, lower: range.lowerBound),
            canIncrease: SettingsStep.canIncrease(comfort.tintStrength, upper: range.upperBound),
            onDecrease: { edit { nudgeStrength(by: -1) } },
            onIncrease: { edit { nudgeStrength(by: 1) } }
        )
    }

    private func nudgeStrength(by delta: Int) {
        let range = ComfortRanges.tintStrength
        model.settings.comfort.tintStrength = SettingsStep.moved(
            comfort.tintStrength, by: delta,
            perUnit: ComfortRanges.tintStrengthPerUnit,
            lower: range.lowerBound, upper: range.upperBound)
    }

    // MARK: Dim (light pages only)

    private var dimStepper: some View {
        let range = ComfortRanges.dimRange(for: comfort, theme: settings.theme)
        return SettingsStepperRow(
            theme: theme,
            title: Text("Dim the page"),
            note: Text("Takes a little brightness off the page."),
            value: Text(comfort.dim, format: .percent.precision(.fractionLength(0))),
            decreaseLabel: Text("Dim less"),
            increaseLabel: Text("Dim more"),
            canDecrease: SettingsStep.canDecrease(comfort.dim, lower: range.lowerBound),
            canIncrease: SettingsStep.canIncrease(comfort.dim, upper: range.upperBound),
            onDecrease: { edit { nudgeDim(by: -1) } },
            onIncrease: { edit { nudgeDim(by: 1) } }
        )
    }

    private func nudgeDim(by delta: Int) {
        let range = ComfortRanges.dimRange(for: comfort, theme: settings.theme)
        model.settings.comfort.dim = SettingsStep.moved(
            comfort.dim, by: delta,
            perUnit: ComfortRanges.dimPerUnit,
            lower: range.lowerBound, upper: range.upperBound)
    }

    // MARK: Fine grain

    private var grainGroup: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsToggleRow(
                theme: theme,
                title: Text("Fine grain"),
                detail: Text("A fixed, very fine texture over the page. It never moves."),
                isOn: comfort.grain
            ) {
                edit { model.settings.comfort.grain.toggle() }
            }
            if comfort.grain {
                Hairline(theme: theme)
                grainStepper
            }
        }
    }

    private var grainStepper: some View {
        let range = ComfortRanges.grainOpacity
        return SettingsStepperRow(
            theme: theme,
            title: Text("Grain strength"),
            value: Text(comfort.grainOpacity, format: .percent.precision(.fractionLength(0))),
            decreaseLabel: Text("Weaker grain"),
            increaseLabel: Text("Stronger grain"),
            canDecrease: SettingsStep.canDecrease(comfort.grainOpacity, lower: range.lowerBound),
            canIncrease: SettingsStep.canIncrease(comfort.grainOpacity, upper: range.upperBound),
            onDecrease: { edit { nudgeGrain(by: -1) } },
            onIncrease: { edit { nudgeGrain(by: 1) } }
        )
    }

    private func nudgeGrain(by delta: Int) {
        let range = ComfortRanges.grainOpacity
        model.settings.comfort.grainOpacity = SettingsStep.moved(
            comfort.grainOpacity, by: delta,
            perUnit: ComfortRanges.grainPerUnit,
            lower: range.lowerBound, upper: range.upperBound)
    }

    // MARK: Gentle focus

    private var focusRow: some View {
        SettingsToggleRow(
            theme: theme,
            title: Text("Gentle focus"),
            detail: Text("Dims the lines around the one you are on while you read. It moves one line at a time, only when you tap or press a key."),
            isOn: comfort.gentleFocus
        ) {
            edit { model.settings.comfort.gentleFocus.toggle() }
        }
    }

    // MARK: Extra line spacing

    private var lineSpacingStepper: some View {
        let range = ComfortRanges.extraLineHeight
        return SettingsStepperRow(
            theme: theme,
            title: Text("Extra line spacing"),
            note: Text("Added to your line height while the filter is on."),
            value: Text(comfort.extraLineHeight, format: .number.precision(.fractionLength(2))),
            decreaseLabel: Text("Less line spacing"),
            increaseLabel: Text("More line spacing"),
            canDecrease: SettingsStep.canDecrease(comfort.extraLineHeight, lower: range.lowerBound),
            canIncrease: SettingsStep.canIncrease(comfort.extraLineHeight, upper: range.upperBound),
            onDecrease: { edit { nudgeLineSpacing(by: -1) } },
            onIncrease: { edit { nudgeLineSpacing(by: 1) } }
        )
    }

    private func nudgeLineSpacing(by delta: Int) {
        let range = ComfortRanges.extraLineHeight
        model.settings.comfort.extraLineHeight = SettingsStep.moved(
            comfort.extraLineHeight, by: delta,
            perUnit: ComfortRanges.extraLinePerUnit,
            lower: range.lowerBound, upper: range.upperBound)
    }

    // MARK: Reset

    /// Puts the filter back to the set DRCore ships (the tint, strength, dimming, grain and focus it starts with).
    private var resetButton: some View {
        HStack {
            Button {
                model.settings.comfort = ComfortFilter()
            } label: {
                Text("Reset the comfort filter")
            }
            .buttonStyle(ThemedButtonStyle(theme, kind: .secondary))
            Spacer(minLength: 0)
        }
    }
}
