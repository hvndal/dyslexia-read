import AVFoundation
import SwiftUI
import DRCore

/// Settings. One scrolling page of quiet sections, each under a hairline and a serif title.
///
/// Design: "Nordic reader" (docs/CONTRACT-R2.md section 4): type-led, airy, rules instead of boxes, no
/// shadows or gradients, one oak accent, 24 pt side margins (56 pt on iPad). Everything changes the page at
/// once and nothing moves. The ScrollView is the only scrolling in the app and is never driven by code.
///
/// Controls are plain Buttons (see SettingsControls.swift). A chosen state is a check mark and the word
/// "Selected" or "On", never colour alone. Liquid Glass appears only on the Done button, through `chromeGlass`.
///
/// Round 3 (docs/CONTRACT-R3.md): the whole screen is drawn from `settings.effectiveTheme`, the page as the reader
/// draws it, so the Comfort filter's tint and dimming show on every row the moment they change (RootView paints the
/// matching grain). The plain chosen theme (`settings.theme`) is only used for limits, because `ReaderSettings`
/// clamps against it. The Comfort filter section sits right under the live preview; the line height controls end
/// with a sentence with accents, set the way the reader sets accented text.
///
/// Symbols relied on from other agents: DRCore (core4) ComfortFilter, ReaderSettings.comfortOn / .comfort /
/// .effective() / .effectiveTheme, AccentSupport; Reader (reader3) ReaderTypesetter.metrics(settings:availableWidth:)
/// and VoiceCatalog (through SettingsVoices and SettingsPersonalVoice in SettingsSpeech.swift).
///
/// Written without a compiler on this machine: unverified until macOS CI.
@MainActor
struct SettingsView: View {
    let model: AppModel

    @State private var sampler = SettingsSpeechSampler()
    @State private var naturalSampler = NaturalSpeaker()
    @State private var naturalSampling = false
    @State private var voices: [SettingsVoice] = []
    @State private var voiceListOpen = false
    @State private var moreOpen = false
    /// True when the phone only has the basic, flat-sounding voice for this language.
    @State private var onlyBasicVoices = false
    @State private var personalAccess: PersonalVoiceAccess = .notDetermined

    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.scenePhase) private var scenePhase

    init(model: AppModel) {
        self.model = model
    }

    /// The page as the reader draws it: the chosen theme, tinted and dimmed while the Comfort filter is on.
    private var theme: Theme { model.settings.effectiveTheme }
    /// The chosen theme without the filter. Limits come from here (`ReaderSettings.sanitize()` clamps against it).
    private var baseTheme: Theme { model.settings.theme }
    private var settings: ReaderSettings { model.settings }

    private var margin: CGFloat {
        sizeClass == .regular ? Metrics.marginPad : Metrics.marginPhone
    }

    var body: some View {
        GeometryReader { proxy in
            // Width left for text after the side margins: what the reader is given, and what it measures with.
            let available = max(120, proxy.size.width - margin * 2)
            let contentWidth = min(available, Metrics.readingColumn)
            VStack(spacing: 0) {
                topBar
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        // Groups: a ViewBuilder block is safest at ten children or fewer.
                        Group {
                            previewSection(width: contentWidth)
                            startPointSection
                            SettingsComfortSection(model: model, width: contentWidth)
                            pageColourSection
                            fontSection
                            textSizeSection
                            listeningSection
                            moreButton
                        }
                        if moreOpen {
                            Group {
                                lineLengthSection(available: available)
                                spacingSection
                                lineHeightSection(width: contentWidth)
                                readingGuideSection
                                marginGuideSection
                                SettingsEyeComfortSection(model: model, theme: theme)
                                lookSection
                                SettingsRecapSection(model: model, theme: theme)
                                SettingsLabsSection(model: model, theme: theme)
                            }
                        }
                        if moreOpen {
                            plainReaderSection
                        }
                        Group {
                            SettingsPlusSection(model: model, theme: theme)
                            researchSection
                            doneRow
                        }
                    }
                    .screenMargins()
                    .padding(.bottom, 24)
                }
            }
        }
        .background(theme.bgColor.ignoresSafeArea())
        .onAppear {
            refreshVoices()
        }
        .onChange(of: scenePhase) { _, phase in
            // Back from iOS Settings (a voice may have been recorded or allowed there).
            if phase == .active {
                refreshVoices()
            }
        }
        .onDisappear {
            stopSample()
            sampler.shutDown()
        }
    }

    /// The quiet switch at the end of "More settings": an ordinary-looking reader, with the old look kept.
    private var plainReaderSection: some View {
        SettingsSection(
            theme: theme,
            title: Text("Plain reader"),
            note: Text("Looks like an ordinary book app: the device font, normal spacing and no guides. Turn it off to get your settings back.")
        ) {
            Toggle(isOn: Binding(
                get: { settings.isPlain },
                set: { model.settings = settings.settingPlain($0) }
            )) {
                Text("Plain reader")
                    .font(ChromeFont.label(.body))
                    .foregroundStyle(theme.textColor)
            }
            .tint(theme.accentColor)
        }
    }

    /// Reads the installed voices and the Personal Voice answer again.
    private func refreshVoices() {
        voices = SettingsVoices.available()
        onlyBasicVoices = VoiceCatalog.hasOnlyBasicVoices(for: AppLanguage.code)
        personalAccess = SettingsPersonalVoice.access()
    }

    // MARK: Bar and Done

    private var topBar: some View {
        HStack(alignment: .center, spacing: 16) {
            Text("Settings")
                .font(ChromeFont.serifTitle(.title))
                .foregroundStyle(theme.textColor)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
            doneButton
        }
        .screenMargins()
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) {
            Hairline(theme: theme)
        }
    }

    /// The Settings Done button, one of the few places static Liquid Glass is allowed. `ChromeGlassButtonStyle`
    /// uses the glass when `glassChrome` is on and the flat surface with a hairline otherwise.
    private var doneButton: some View {
        Button {
            model.closeSubscreen()
        } label: {
            Text("Done")
        }
        .buttonStyle(ChromeGlassButtonStyle(theme, enabled: settings.glassChrome))
    }

    private var doneRow: some View {
        HStack {
            doneButton
            Spacer(minLength: 0)
        }
    }

    /// Shows or hides the fine tuning, at once.
    private var moreButton: some View {
        Button {
            moreOpen.toggle()
        } label: {
            Group {
                if moreOpen {
                    Text("Fewer settings")
                } else {
                    Text("More settings")
                }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(ThemedButtonStyle(theme, kind: .secondary))
        .padding(.vertical, 16)
    }

    // MARK: Live preview

    private func previewSection(width: CGFloat) -> some View {
        SettingsSection(
            theme: theme,
            title: Text("Live preview"),
            note: Text("This is how the reader will set your text.")
        ) {
            previewSample(.plain, width: width)
        }
    }

    /// One sample set exactly as the reader would set it with the current settings, on the page the reader draws.
    private func previewSample(_ sample: SettingsPreviewSample, width: CGFloat) -> some View {
        SettingsSampleText(
            text: sample.text,
            settings: settings,
            fontId: settings.fontId,
            language: sample.language,
            availableWidth: width,
            maxLines: 4,
            label: sample.text
        )
    }

    /// A sentence with accents, set with the line height the reader would use for it, so the extra room accented
    /// text gets between lines can be seen while the line height is adjusted.
    private func accentPreview(width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Hairline(theme: theme)
                .padding(.bottom, 16)
            SettingsSubheading(
                theme: theme,
                title: Text("With accents"),
                note: Text("Accented letters get a little more room between lines, so the marks never touch the line above.")
            )
            previewSample(.accents, width: width)
        }
        .padding(.top, 16)
    }

    // MARK: Start point

    private var startPointSection: some View {
        SettingsSection(
            theme: theme,
            title: Text("Start point"),
            note: Text("One tap sets up the page. You can change anything after.")
        ) {
            SettingsList(theme: theme, data: Preset.all) { preset in
                SettingsChoiceRow(
                    theme: theme,
                    title: Text(preset.localizedName),
                    detail: Text(preset.localizedBlurb),
                    selected: SettingsPresetMatch.isActive(preset, settings: settings)
                ) {
                    model.apply(preset)
                }
            }
        }
    }

    // MARK: Page colour

    private var pageColourSection: some View {
        SettingsSection(theme: theme, title: Text("Page color")) {
            SettingsList(theme: theme, data: Theme.all) { option in
                SettingsChoiceRow(
                    theme: theme,
                    title: Text(option.localizedName),
                    detail: Text(option.localizedBlurb),
                    selected: settings.themeId == option.id,
                    leading: AnyView(swatch(option))
                ) {
                    model.settings.themeId = option.id
                }
            }
        }
    }

    /// The colours of one theme: its page, with "Aa" in its ink.
    private func swatch(_ option: Theme) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10)
        return Text(verbatim: "Aa")
            .font(ChromeFont.serifTitle(.title3))
            .foregroundStyle(option.textColor)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(width: 52, height: 52)
            .background(option.bgColor, in: shape)
            .overlay(shape.strokeBorder(theme.mutedColor, lineWidth: 1))
            .accessibilityHidden(true)
    }

    // MARK: Font

    private var fontSection: some View {
        SettingsSection(theme: theme, title: Text("Font")) {
            SettingsList(theme: theme, data: ReaderFont.all) { face in
                SettingsChoiceRow(
                    theme: theme,
                    title: Text(face.localizedName),
                    selected: settings.fontId == face.id,
                    titleFont: SettingsFont.specimen(fontId: face.id, size: 20, relativeTo: .title3)
                ) {
                    model.settings.fontId = face.id
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                Button {
                    model.go(.calibration)
                } label: {
                    Text("Find my fastest font")
                }
                .buttonStyle(ThemedButtonStyle(theme, kind: .secondary))
                SettingsNote(
                    theme: theme,
                    text: Text("Read a few short passages in different fonts and see which one is quickest for you.")
                )
            }
            .padding(.top, 16)
        }
    }

    // MARK: Text size

    private var textSizeSection: some View {
        SettingsSection(theme: theme, title: Text("Text size")) {
            SettingsStepperRow(
                theme: theme,
                title: Text("Text size"),
                value: Text("\(settings.sizePt) pt"),
                decreaseLabel: Text("Smaller text"),
                increaseLabel: Text("Larger text"),
                canDecrease: settings.sizePt > Typo.sizePt.lowerBound,
                canIncrease: settings.sizePt < Typo.sizePt.upperBound,
                onDecrease: { model.settings.sizePt -= 1 },
                onIncrease: { model.settings.sizePt += 1 }
            )
        }
    }

    // MARK: Line length

    private func lineLengthSection(available: CGFloat) -> some View {
        // The reader's own measurement, so this number matches what the page really shows.
        let metrics = ReaderTypesetter.metrics(settings: settings, availableWidth: available)
        return SettingsSection(
            theme: theme,
            title: Text("Line length"),
            note: Text("Shorter lines are easier to follow. About 45 is a good start.")
        ) {
            SettingsStepperRow(
                theme: theme,
                title: Text("Characters per line"),
                value: Text(settings.cpl, format: .number),
                decreaseLabel: Text("Shorter lines"),
                increaseLabel: Text("Longer lines"),
                canDecrease: LineLengthStep.canGoDown(settings.cpl),
                canIncrease: LineLengthStep.canGoUp(settings.cpl),
                onDecrease: { model.settings.cpl = LineLengthStep.down(settings.cpl) },
                onIncrease: { model.settings.cpl = LineLengthStep.up(settings.cpl) }
            )
            HStack(spacing: 8) {
                SettingsPillButton(
                    theme: theme,
                    title: Text("Narrow \(LineLengthStep.narrow)"),
                    selected: settings.cpl == LineLengthStep.narrow
                ) {
                    model.settings.cpl = LineLengthStep.narrow
                }
                SettingsPillButton(
                    theme: theme,
                    title: Text("Standard \(LineLengthStep.standard)"),
                    selected: settings.cpl == LineLengthStep.standard
                ) {
                    model.settings.cpl = LineLengthStep.standard
                }
                Spacer(minLength: 0)
            }
            SettingsNote(theme: theme, text: Text("About \(metrics.measuredCpl) characters per line on this device"))
                .padding(.top, 4)
            if metrics.clamped {
                SettingsNote(
                    theme: theme,
                    text: Text("This screen is narrower than that setting, so lines are a little shorter.")
                )
                .padding(.top, 4)
            }
        }
    }

    // MARK: Spacing

    /// Three density cards (Compact, Open, Relaxed; docs/CONTRACT-R4.md section 1), then the fine controls.
    private var spacingSection: some View {
        SettingsSection(
            theme: theme,
            title: Text("Spacing"),
            note: Text("Pick a starting point, then fine-tune it below.")
        ) {
            SettingsDensityCards(model: model, theme: theme)
            VStack(alignment: .leading, spacing: 0) {
                SettingsStepperRow(
                    theme: theme,
                    title: Text("Letter spacing"),
                    note: Text("Gaps between words widen with it, so words stay easy to tell apart."),
                    value: Text(settings.letterEm, format: .percent.precision(.fractionLength(0))),
                    decreaseLabel: Text("Less letter spacing"),
                    increaseLabel: Text("More letter spacing"),
                    canDecrease: SettingsStep.canDecrease(settings.letterEm, lower: Typo.letterEm.lowerBound),
                    canIncrease: SettingsStep.canIncrease(settings.letterEm, upper: Typo.letterEm.upperBound),
                    onDecrease: { nudgeLetterSpacing(by: -1) },
                    onIncrease: { nudgeLetterSpacing(by: 1) }
                )
                Hairline(theme: theme)
                SettingsParagraphStepper(model: model, theme: theme)
            }
            .padding(.top, 16)
        }
    }

    private func nudgeLetterSpacing(by delta: Int) {
        model.settings.letterEm = SettingsStep.moved(
            settings.letterEm, by: delta,
            perUnit: SettingsRanges.letterPerUnit,
            lower: Typo.letterEm.lowerBound, upper: Typo.letterEm.upperBound)
    }

    // MARK: Line height

    private func lineHeightSection(width: CGFloat) -> some View {
        // What the page really uses can be more than the number above: the comfort filter adds a little, and
        // accented text has a floor so marks never touch the line above. Text in the device language is the case
        // Settings can know about; the reader applies the same floor to each document's own language.
        let language = AppLanguage.code
        let onPage = SettingsAccent.lineHeight(settings: settings, language: language)
        let reasons = SettingsAccent.reasons(settings: settings, language: language)
        return SettingsSection(theme: theme, title: Text("Line height")) {
            SettingsStepperRow(
                theme: theme,
                title: Text("Space between lines"),
                value: Text(settings.lineHeight, format: .number.precision(.fractionLength(2))),
                decreaseLabel: Text("Less space between lines"),
                increaseLabel: Text("More space between lines"),
                canDecrease: SettingsStep.canDecrease(settings.lineHeight, lower: Typo.lineHeight.lowerBound),
                canIncrease: SettingsStep.canIncrease(settings.lineHeight, upper: Typo.lineHeight.upperBound),
                onDecrease: { nudgeLineHeight(by: -1) },
                onIncrease: { nudgeLineHeight(by: 1) }
            )
            if reasons.any {
                SettingsValueLine(
                    theme: theme,
                    title: Text("On the page"),
                    value: Text(onPage, format: .number.precision(.fractionLength(2)))
                )
                .padding(.top, 8)
                if reasons.comfort {
                    SettingsNote(theme: theme, text: Text("The comfort filter adds a little space between lines while it is on."))
                        .padding(.top, 4)
                }
                if reasons.accents {
                    SettingsNote(
                        theme: theme,
                        text: Text("Text in your language needs a little more room between lines, so accents never touch the line above.")
                    )
                    .padding(.top, 4)
                }
            }
            accentPreview(width: width)
        }
    }

    private func nudgeLineHeight(by delta: Int) {
        model.settings.lineHeight = SettingsStep.moved(
            settings.lineHeight, by: delta,
            perUnit: SettingsRanges.lineHeightPerUnit,
            lower: Typo.lineHeight.lowerBound, upper: Typo.lineHeight.upperBound)
    }

    // MARK: Reading guide

    private var readingGuideSection: some View {
        SettingsSection(
            theme: theme,
            title: Text("Reading guide"),
            note: Text("A guide marks your line. It moves one line at a time, only when you tap or press a key.")
        ) {
            SettingsList(theme: theme, data: RulerMode.allCases) { mode in
                SettingsChoiceRow(
                    theme: theme,
                    title: Text(mode.localizedLabel),
                    detail: Text(mode.localizedBlurb),
                    selected: settings.ruler == mode
                ) {
                    model.settings.ruler = mode
                }
            }
            if settings.comfortOn && settings.comfort.gentleFocus {
                SettingsNote(
                    theme: theme,
                    text: Text("The comfort filter is using its gentle focus band for now. Your choice here comes back when you turn the filter off.")
                )
                .padding(.top, 8)
            }
            // The focus band is drawn when it is chosen here, or when the comfort filter swaps it in.
            if settings.effective().ruler == .lightbox {
                dimStepper
                    .padding(.top, 8)
            }
        }
    }

    /// The strongest focus dim the reader will draw: the chosen theme's limit (what `ReaderSettings.sanitize()`
    /// clamps the stored value against) and, while the Comfort filter is on, also the tinted page's limit
    /// (what `effective()` caps against). Found by asking `effective()` itself, so the two can never disagree.
    private var dimCap: Double {
        var probe = settings
        probe.lightboxDim = 1 // `didSet` caps this at the chosen theme's limit.
        return probe.effective().lightboxDim
    }

    private var dimStepper: some View {
        // The value and limits are the ones the reader draws, so every step changes the page.
        let cap = dimCap
        let range = min(ReaderSettings.lightboxDimMin, cap)...cap
        let shown = settings.effective().lightboxDim
        return SettingsStepperRow(
            theme: theme,
            title: Text("Gentle focus dim"),
            note: Text("The page color sets the strongest dimming allowed, so dimmed lines stay readable."),
            value: Text(shown, format: .percent.precision(.fractionLength(0))),
            decreaseLabel: Text("Less dimming"),
            increaseLabel: Text("More dimming"),
            canDecrease: SettingsStep.canDecrease(shown, lower: range.lowerBound),
            canIncrease: SettingsStep.canIncrease(shown, upper: range.upperBound),
            onDecrease: { nudgeDim(by: -1, from: shown, in: range) },
            onIncrease: { nudgeDim(by: 1, from: shown, in: range) }
        )
    }

    /// Steps from the value the reader draws (not the stored one, which may sit above the tinted page's limit),
    /// so a step down is never swallowed by the cap.
    private func nudgeDim(by delta: Int, from shown: Double, in range: ClosedRange<Double>) {
        model.settings.lightboxDim = SettingsStep.moved(
            shown, by: delta,
            perUnit: SettingsRanges.dimPerUnit,
            lower: range.lowerBound, upper: range.upperBound)
    }

    // MARK: Margin guide

    private var marginGuideSection: some View {
        SettingsSection(theme: theme, title: Text("Margin guide")) {
            SettingsToggleRow(
                theme: theme,
                title: Text("Show a margin guide"),
                detail: Text("A faint line in the left margin. Studies suggest it helps your eye find the start of each line, but it does not make reading faster."),
                isOn: settings.marginGuide
            ) {
                model.settings.marginGuide.toggle()
            }
        }
    }

    // MARK: Look (Liquid Glass)

    /// Liquid Glass exists on iOS 26 and later. Older systems always show the flat bars, so the choice is
    /// not offered there.
    @ViewBuilder
    private var lookSection: some View {
        if #available(iOS 26.0, *) {
            SettingsSection(theme: theme, title: Text("Look")) {
                SettingsToggleRow(
                    theme: theme,
                    title: Text("Liquid Glass bars"),
                    detail: Text("Static, never animated. Turn off for a flat page."),
                    isOn: settings.glassChrome
                ) {
                    model.settings.glassChrome.toggle()
                }
            }
        }
    }

    // MARK: Listening

    private var listeningSection: some View {
        SettingsSection(
            theme: theme,
            title: Text("Listening"),
            note: Text("Hear your text read aloud while you follow along.")
        ) {
            VStack(alignment: .leading, spacing: 0) {
                voiceSummaryRow
                if voiceListOpen {
                    Hairline(theme: theme)
                    voiceList
                }
                SettingsNaturalVoice(model: model, theme: theme, chosen: speakSample)
                if onlyBasicVoices && NaturalVoice.style(fromVoiceId: settings.voiceId) == nil {
                    SettingsNote(
                        theme: theme,
                        text: Text("Does the voice sound robotic? Open iPhone Settings > Accessibility > Read & Speak (or Spoken Content) > Voices, and download an Enhanced or Premium voice. Lagom then uses it.")
                    )
                    .padding(.vertical, 12)
                }
            }
            Hairline(theme: theme)
            personalVoiceBlock
            SettingsPlusNote(theme: theme, text: Text("Personal Voice is part of Lagom Plus."))
                .padding(.bottom, 10)
            Hairline(theme: theme)
            speedStepper
            sampleButton
                .padding(.top, 16)
            SettingsHighlightGroup(model: model, theme: theme)
                .padding(.top, 24)
            // One child for the timers keeps this ViewBuilder block at ten children or fewer.
            VStack(alignment: .leading, spacing: 0) {
                timerGroup(
                    title: Text("Tired-eyes reminder"),
                    note: Text("A calm suggestion to listen instead. Never interrupts."),
                    options: SettingsListeningOptions.tiredNudge,
                    current: settings.tiredNudgeMinutes
                ) { minutes in
                    model.settings.tiredNudgeMinutes = minutes
                }
                .padding(.top, 24)
                timerGroup(
                    title: Text("Sleep timer default"),
                    note: Text("Listening stops by itself after this long. You can change it while listening."),
                    options: SettingsListeningOptions.sleepTimer,
                    current: settings.sleepTimerMinutes
                ) { minutes in
                    // "Off" is always free; a sleep timer needs Plus (the reader ignores it without Plus).
                    if minutes > 0 && !SettingsPlusGate.allows(.sleepTimer) {
                        model.showPlus(.sleepTimer) { model.settings.sleepTimerMinutes = minutes }
                    } else {
                        model.settings.sleepTimerMinutes = minutes
                    }
                }
                .padding(.top, 24)
                SettingsPlusNote(theme: theme, text: Text("The sleep timer is part of Lagom Plus."))
                    .padding(.top, 8)
            }
        }
    }

    /// A title, a short note and one button row per choice. Plain Buttons, so nothing animates.
    private func timerGroup(
        title: Text,
        note: Text,
        options: [Int],
        current: Int,
        choose: @escaping (Int) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            title
                .font(ChromeFont.label(.body, bold: true))
                .foregroundStyle(theme.textColor)
                .accessibilityAddTraits(.isHeader)
            SettingsNote(theme: theme, text: note)
                .padding(.top, 4)
                .padding(.bottom, 8)
            SettingsList(theme: theme, data: options) { minutes in
                SettingsChoiceRow(
                    theme: theme,
                    title: SettingsListeningOptions.label(minutes),
                    selected: current == minutes
                ) {
                    choose(minutes)
                }
            }
        }
    }

    /// The chosen natural voice, when one is chosen and downloaded.
    private var naturalStyle: String? {
        NaturalVoiceStore.shared.isInstalled ? NaturalVoice.style(fromVoiceId: settings.voiceId) : nil
    }

    private var effectiveVoiceId: String? {
        // Its own id, so no iPhone voice in the list is shown as selected.
        if naturalStyle != nil { return settings.voiceId }
        return SettingsVoices.effectiveId(settings.voiceId, in: voices)
    }

    private var currentVoice: SettingsVoice? {
        voices.first { $0.id == effectiveVoiceId }
    }

    /// The row that shows the chosen voice and opens or closes the list.
    private var voiceSummaryRow: some View {
        Button {
            voiceListOpen.toggle()
        } label: {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Voice")
                        .font(ChromeFont.label(.body, bold: true))
                        .foregroundStyle(theme.textColor)
                    currentVoiceName
                        .font(ChromeFont.label(.subheadline))
                        .foregroundStyle(theme.mutedColor)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 6) {
                    Image(systemName: voiceListOpen ? "chevron.up" : "chevron.down")
                        .imageScale(.small)
                    if voiceListOpen {
                        Text("Hide")
                    } else {
                        Text("Change")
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
        .accessibilityHint(Text("Shows or hides the list of voices"))
    }

    private var currentVoiceName: Text {
        if let style = naturalStyle {
            let index = NaturalVoice.styles.firstIndex(of: style) ?? 0
            return Text("Natural voice \(index + 1)")
        }
        if let voice = currentVoice {
            return Text(verbatim: voice.name)
        }
        return Text("Device default")
    }

    /// "Device default" first, then the installed voices for this language and English, in the reader's own
    /// order (`VoiceCatalog`): the person's own voices at the top, then premium, enhanced and default voices.
    private var voiceList: some View {
        let choices: [SettingsVoice?] = [nil] + voices.map { Optional($0) }
        return SettingsList(theme: theme, data: choices) { choice in
            voiceChoiceRow(choice)
        }
    }

    @ViewBuilder
    private func voiceChoiceRow(_ choice: SettingsVoice?) -> some View {
        if let voice = choice {
            SettingsChoiceRow(
                theme: theme,
                title: Text(verbatim: voice.name),
                detail: voice.isPersonal ? Text("Your own voice") : Text(verbatim: voice.languageDescription),
                selected: effectiveVoiceId == voice.id
            ) {
                // The person's own voice needs Plus (the reader does not use it without Plus); other voices are free.
                if voice.isPersonal && !SettingsPlusGate.allows(.personalVoice) {
                    model.showPlus(.personalVoice) { chooseVoice(voice.id) }
                } else {
                    chooseVoice(voice.id)
                }
            }
        } else {
            SettingsChoiceRow(
                theme: theme,
                title: Text("Device default"),
                selected: effectiveVoiceId == nil
            ) {
                chooseVoice(nil)
            }
        }
    }

    private func chooseVoice(_ id: String?) {
        model.settings.voiceId = id
        speakSample()
    }

    // MARK: Personal Voice

    /// How many of the person's own voices are installed.
    private var personalVoiceCount: Int {
        voices.filter { $0.isPersonal }.count
    }

    private var personalStatus: PersonalVoiceStatus {
        PersonalVoiceStatus.from(access: personalAccess, voiceCount: personalVoiceCount)
    }

    private var personalTitle: Text {
        Text("Use my own voice (Personal Voice)")
    }

    private var personalExplanation: Text {
        Text("Record your voice in iOS Settings > Accessibility > Personal Voice. It stays on this phone.")
    }

    /// "Use my own voice (Personal Voice)": the explanation, and one line saying where things stand. The row is a
    /// button only when there is something to do (allow it, or use the voice that is ready); otherwise it is plain
    /// text, so nothing tappable does nothing.
    private var personalVoiceBlock: some View {
        let status = personalStatus
        return VStack(alignment: .leading, spacing: 0) {
            if status.canAsk || status.canChoose {
                SettingsChoiceRow(
                    theme: theme,
                    title: personalTitle,
                    detail: personalExplanation,
                    selected: currentVoice?.isPersonal == true
                ) {
                    usePersonalVoice()
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    personalTitle
                        .font(ChromeFont.label(.body, bold: true))
                        .foregroundStyle(theme.textColor)
                    personalExplanation
                        .font(ChromeFont.label(.subheadline))
                        .foregroundStyle(theme.mutedColor)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 10)
                .accessibilityElement(children: .combine)
            }
            personalStateText(status)
                .font(ChromeFont.label(.subheadline, bold: true))
                .foregroundStyle(theme.textColor)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 10)
        }
    }

    /// One plain line for each state. `.denied` also covers a device that cannot use Personal Voice (some report
    /// that as a refusal), and `.noneRecorded` allows for a voice recorded a moment ago that the system lists only
    /// after the app is opened again.
    private func personalStateText(_ status: PersonalVoiceStatus) -> Text {
        switch status {
        case .unsupported:
            return Text("Personal Voice is not available on this device.")
        case .notAsked:
            return Text("Not allowed yet. Tap to allow this app to use it.")
        case .denied:
            return Text("Not allowed. Check Personal Voice in iOS Settings. Some devices do not support it.")
        case .noneRecorded:
            return Text("Allowed, but no voice found yet. If you just recorded one, open the app again.")
        case .ready:
            return Text("Voices ready to use: \(personalVoiceCount)")
        }
    }

    /// Asks once when the question has not been answered; otherwise uses the person's own voice.
    private func usePersonalVoice() {
        // Personal Voice is Lagom Plus: without it, open the Plus screen before asking iOS or choosing the voice.
        guard SettingsPlusGate.allows(.personalVoice) else {
            model.showPlus(.personalVoice) { usePersonalVoice() }
            return
        }
        let status = personalStatus
        if status.canAsk {
            SettingsPersonalVoice.request { answer in
                personalAccess = answer
                voices = SettingsVoices.available()
            }
        } else if status.canChoose, let own = voices.first(where: { $0.isPersonal }) {
            chooseVoice(own.id)
        }
    }

    /// 0.7x to 2.0x in steps of 0.05 (docs/CONTRACT-R4.md section 3). Speeds above 1.25x are marked Plus; Settings
    /// never blocks or clamps a speed because of Plus.
    private var speedStepper: some View {
        let range = SettingsSpeed.range
        let rate = settings.ttsRate
        return VStack(alignment: .leading, spacing: 4) {
            SettingsStepperRow(
                theme: theme,
                title: Text("Speaking speed"),
                note: Text("1.0\u{00D7} is the voice's normal pace."),
                value: Text("\(rate, format: .number.precision(.fractionLength(1...2)))\u{00D7}"),
                decreaseLabel: Text("Slower"),
                increaseLabel: Text("Faster"),
                canDecrease: SettingsStep.canDecrease(rate, lower: range.lowerBound),
                canIncrease: SettingsStep.canIncrease(rate, upper: range.upperBound),
                onDecrease: { model.settings.ttsRate = SettingsSpeed.moved(rate, by: -1) },
                onIncrease: {
                    let next = SettingsSpeed.moved(rate, by: 1)
                    if SettingsSpeed.isPlus(next) && !SettingsPlusGate.allows(.fastSpeech) {
                        model.showPlus(.fastSpeech) { model.settings.ttsRate = next }
                    } else {
                        model.settings.ttsRate = next
                    }
                }
            )
            if SettingsSpeed.isPlus(rate) {
                SettingsPlusNote(theme: theme, text: Text("Speeds above 1.25\u{00D7} are part of Lagom Plus."))
            }
        }
    }

    private var sampleButton: some View {
        HStack {
            Button {
                if isSampling {
                    stopSample()
                } else {
                    speakSample()
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: isSampling ? "stop.fill" : "speaker.wave.2")
                        .imageScale(.small)
                    if isSampling {
                        Text("Stop sample")
                    } else {
                        Text("Hear a sample")
                    }
                }
            }
            .buttonStyle(ThemedButtonStyle(theme, kind: .secondary))
            Spacer(minLength: 0)
        }
    }

    private func speakSample() {
        // The speed the reader would really use: above 1.25x only with Plus (same rule as ReaderFeatures).
        let rate = Entitlement.allowedTTSRate(settings.ttsRate, isPlus: PurchaseManager.shared.isPlus)
        stopSample()
        if let style = naturalStyle, let language = NaturalVoice.language(for: AppLanguage.code) {
            naturalSampling = true
            naturalSampler.onFinish = { naturalSampling = false }
            naturalSampler.onInterrupted = { naturalSampling = false }
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
            try? AVAudioSession.sharedInstance().setActive(true)
            let words = sampleSentence().split(separator: " ").map(String.init)
            naturalSampler.start(words: words, language: language, style: style, rate: rate)
            return
        }
        sampler.speak(sampleSentence(), voiceId: effectiveVoiceId, ttsRate: rate)
    }

    private var isSampling: Bool { naturalSampling || sampler.isSpeaking }

    private func stopSample() {
        naturalSampler.stop()
        naturalSampling = false
        sampler.stop()
    }

    private static let englishSample = "This is how the voice sounds at this speed."

    /// The sample is said in the language of the voice: the device language, or English for an English voice.
    private func sampleSentence() -> String {
        if let voice = currentVoice, voice.languageCode == "en", AppLanguage.code != "en" {
            return Self.englishSample
        }
        return String(localized: "This is how the voice sounds at this speed.")
    }

    // MARK: Research

    private var researchSection: some View {
        SettingsSection(
            theme: theme,
            title: Text("What the research says"),
            note: Text("Each label says how strong the evidence is. It does not say how well something will work for you.")
        ) {
            SettingsResearchList(theme: theme)
        }
    }
}
