import SwiftUI
import DRCore

/// Reading view: how the text moves, the reading guide, what else the reader shows, and the start points.
@MainActor
struct SettingsReadingPage: View {
    @Environment(AppModel.self) private var model

    /// The way back after a start point was tapped.
    @State private var undo: SettingsUndo?

    /// "Off" comes last, after the guides.
    private static let guides: [RulerMode] = [.grey, .shade, .underline, .lightbox, .off]

    var body: some View {
        let settings = model.settings
        SettingsScaffold(preview: true) { _, _ in
            RowStack(spacing: 8) {
                ChoicePill(title: Text("Pages"), selected: settings.layout == .pages, symbol: "book", fillsWidth: true) {
                    model.settings.layout = .pages
                }
                ChoicePill(title: Text("Scroll"), selected: settings.layout == .scroll, symbol: "arrow.up.and.down",
                           fillsWidth: true) {
                    model.settings.layout = .scroll
                }
            }
            .settingsAnchor(.layout)

            guide(settings)
                .settingsAnchor(.guide)
            // The dimmed band is drawn when it is chosen here, or when the Comfort filter swaps it in.
            if settings.effective().ruler == .lightbox {
                guideDim
                    .settingsAnchor(.guideDim)
            }

            switches(settings)

            startPoint(settings)
                .settingsAnchor(.startPoint)

            LinkRow(title: Text("Labs"), detail: Text("One word at a time, bold word starts")) {
                model.settingsPage = .labs
            }
            .settingsAnchor(.labs)
        }
    }

    private func guide(_ settings: ReaderSettings) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(LocalizedStringKey("Reading guide"))
            SmallPrint(Text("A guide marks your line. It moves one line at a time, only when you tap or press a key."))
                .padding(.top, 2)
                .padding(.bottom, 6)
            ForEach(Self.guides) { mode in
                ChoiceRow(title: Text(mode.localizedLabel), detail: Text(mode.localizedBlurb),
                          selected: settings.ruler == mode) {
                    model.settings.ruler = mode
                }
            }
            if settings.comfortOn && settings.comfort.gentleFocus {
                SmallPrint(Text("The comfort filter is using its gentle focus band for now. Your choice here comes back when you turn the filter off."))
                    .padding(.top, 8)
            }
        }
    }

    /// The strongest focus dim the reader will draw: the page's limit and, while the Comfort filter is on, the
    /// tinted page's limit. Found by asking `effective()`, so the two never disagree.
    private var dimCap: Double {
        var probe = model.settings
        probe.lightboxDim = 1
        return probe.effective().lightboxDim
    }

    private var guideDim: some View {
        let cap = dimCap
        let range = min(ReaderSettings.lightboxDimMin, cap)...cap
        // The value the reader draws, so every step changes the page.
        let shown = model.settings.effective().lightboxDim
        func nudge(_ delta: Int) {
            model.settings.lightboxDim = SettingsStep.moved(
                shown, by: delta, perUnit: SettingsRanges.dimPerUnit,
                lower: range.lowerBound, upper: range.upperBound)
        }
        return VStack(alignment: .leading, spacing: 6) {
            StepRow(title: Text("Gentle focus dim"),
                    value: Text(shown, format: .percent.precision(.fractionLength(0))),
                    canLess: SettingsStep.canDecrease(shown, lower: range.lowerBound),
                    canMore: SettingsStep.canIncrease(shown, upper: range.upperBound),
                    onLess: { nudge(-1) }, onMore: { nudge(1) })
            SmallPrint(Text("The page color sets the strongest dimming allowed, so dimmed lines stay readable."))
        }
    }

    private func switches(_ settings: ReaderSettings) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            OnOffRow(title: Text("Pictures"), detail: Text("Show pictures in books"), isOn: settings.showPictures) {
                model.settings.showPictures.toggle()
            }
            .settingsAnchor(.pictures)
            OnOffRow(title: Text("Time left"), detail: Text("About how long to the end of a chapter"),
                     isOn: settings.showTimeLeft) {
                model.settings.showTimeLeft.toggle()
            }
            .settingsAnchor(.timeLeft)
            OnOffRow(title: Text("Margin guide"),
                     detail: Text("A faint line in the left margin. Studies suggest it helps your eye find the start of each line, but it does not make reading faster."),
                     isOn: settings.marginGuide) {
                model.settings.marginGuide.toggle()
            }
            .settingsAnchor(.marginGuide)
            OnOffRow(title: Text("Show where I left off"),
                     detail: Text("When you come back to a text after 15 minutes or more, a calm card shows the last two sentences you read, with a Continue button."),
                     isOn: settings.recapEnabled) {
                model.settings.recapEnabled.toggle()
            }
            .settingsAnchor(.whereLeft)
            OnOffRow(title: Text("Keep the screen on"), detail: Text("While you read, for up to 10 minutes"),
                     isOn: settings.keepAwake) {
                model.settings.keepAwake.toggle()
            }
            .settingsAnchor(.keepScreenOn)
            OnOffRow(title: Text("Plain reader"),
                     detail: Text("Looks like an ordinary book app: the device font, normal spacing and no guides. Turn it off to get your settings back."),
                     isOn: settings.isPlain) {
                model.settings = model.settings.settingPlain(!model.settings.isPlain)
            }
            .settingsAnchor(.plainReader)
        }
    }

    private func startPoint(_ settings: ReaderSettings) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsGroupTitle(title: Text("Start point"),
                               detail: Text("One tap sets up the page. You can change anything after."))
                .padding(.bottom, 6)
            ForEach(Preset.all) { preset in
                ChoiceRow(title: Text(preset.localizedName), detail: Text(preset.localizedBlurb),
                          selected: SettingsPresetMatch.isActive(preset, settings: settings)) {
                    let old = model.settings
                    model.apply(preset)
                    undo = SettingsUndo(from: old, to: model.settings, open: undo)
                }
            }
            // A start point changes the whole page at once, so the way back is one tap too.
            if let undo, undo.fits(settings) {
                AreaButton(Text("Put it back"), symbol: "arrow.uturn.backward", kind: .line, fillsWidth: false) {
                    model.settings = undo.before
                    self.undo = nil
                }
                .padding(.top, 12)
            }
        }
    }
}
