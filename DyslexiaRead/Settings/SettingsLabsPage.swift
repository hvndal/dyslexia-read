import SwiftUI
import DRCore

/// Experiments, all off unless switched on, and paused while the Comfort filter is on so the two never change the
/// page at once. Each one carries an honest line about the evidence.
@MainActor
struct SettingsLabsPage: View {
    @Environment(AppModel.self) private var model
    @Environment(PurchaseManager.self) private var purchases

    var body: some View {
        let settings = model.settings
        let available = SettingsLabs.available(comfortOn: settings.comfortOn)
        SettingsScaffold { _, _ in
            ScreenNote(Text("Experiments you can try. All are off unless you turn them on."))
            if !available {
                SmallPrint(Text("Paused while the comfort filter is on, so the two never change the page at once. Turn the filter off to use them."))
            }

            VStack(alignment: .leading, spacing: 8) {
                OnOffRow(title: Text("One word at a time"),
                         detail: Text("Shows one word in the middle of the screen at a steady pace, with short holds after commas and periods. Back sentence and Pause buttons, no flashing beyond the change of word, and a pause every 10 minutes."),
                         isOn: settings.labOneWord && available,
                         needsPlus: !purchases.isPlus && !settings.labOneWord) {
                    toggle(settings.labOneWord) { model.settings.labOneWord.toggle() }
                }
                .disabled(!available)
                SettingsEvidence(text: Text("One small 2025 study (Moussaoui) tried this as a focus aid. Other studies found that seeing one word at a time can lower understanding, so it is never the default."))
            }
            .settingsAnchor(.oneWord)

            if settings.labOneWord && available {
                pace(settings.oneWordWPM)
                    .settingsAnchor(.pace)
            }

            VStack(alignment: .leading, spacing: 8) {
                OnOffRow(title: Text("Bold word starts"),
                         detail: Text("The first part of each longer word is set a little bolder."),
                         isOn: settings.labBoldStarts && available,
                         needsPlus: !purchases.isPlus && !settings.labBoldStarts) {
                    toggle(settings.labBoldStarts) { model.settings.labBoldStarts.toggle() }
                }
                .disabled(!available)
                SettingsEvidence(text: Text("No study shows this helps; try it if you like it."))
            }
            .settingsAnchor(.boldStarts)
        }
    }

    /// Switching off is always free; switching on without Plus shows the offer first.
    private func toggle(_ isOn: Bool, _ apply: @escaping () -> Void) {
        if isOn || purchases.isPlus {
            apply()
        } else {
            model.showPlus(.labs, then: apply)
        }
    }

    private func pace(_ paceWords: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            StepRow(title: Text("Pace"), value: Text("\(paceWords) words a minute"),
                    canLess: SettingsOneWordSpeed.canDecrease(paceWords),
                    canMore: SettingsOneWordSpeed.canIncrease(paceWords),
                    onLess: { model.settings.oneWordWPM = SettingsOneWordSpeed.moved(paceWords, by: -1) },
                    onMore: { model.settings.oneWordWPM = SettingsOneWordSpeed.moved(paceWords, by: 1) })
            SmallPrint(Text("220 is a calm start."))
        }
    }
}
