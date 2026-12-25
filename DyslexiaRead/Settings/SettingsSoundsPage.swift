import SwiftUI
import DRCore

/// Twelve quiet sounds in two groups. The four noises are free; the others can be heard for a short while first.
/// What plays is named over the list, with the button that stops it.
@MainActor
struct SettingsSoundsPage: View {
    @Environment(AppModel.self) private var model
    @Environment(StudyModel.self) private var study
    @Environment(PurchaseManager.self) private var purchases

    var body: some View {
        let chosen = study.chosenSound
        SettingsScaffold(pinned: { hearBar }) { _, _ in
            VStack(alignment: .leading, spacing: 0) {
                ScreenNote(Text("Tap a sound to hear it. A sample lasts 20 seconds."))
                    .padding(.bottom, 8)
                ChoiceRow(title: Text("No sound"), detail: Text("Silence while you study"), selected: chosen == nil) {
                    study.choose(nil)
                }
                SettingsGroupTitle(title: Text("Noise"), small: true)
                    .padding(.bottom, 4)
                rows(StudySound.allCases.filter { !$0.isPlus }, chosen: chosen)
                SettingsGroupTitle(title: Text("From outdoors and machines"), needsPlus: !purchases.isPlus, small: true)
                    .padding(.bottom, 4)
                rows(StudySound.allCases.filter(\.isPlus), chosen: chosen)
            }
            .settingsAnchor(.soundList)
        }
    }

    private var hearBar: some View {
        let sound = study.trying ?? study.chosenSound
        return SettingsHearBar(name: sound.map { Text(verbatim: SettingsNames.soundString($0)) } ?? Text("No sound"),
                               symbol: StudyWords.soundSymbol(sound), isPlaying: study.trying != nil,
                               canHear: study.canHearSample) {
            if study.trying != nil { study.endTrying() } else { study.tryOut(study.chosenSound) }
        }
    }

    private func rows(_ sounds: [StudySound], chosen: StudySound?) -> some View {
        ForEach(sounds) { sound in
            ChoiceRow(title: Text(verbatim: SettingsNames.soundString(sound)), detail: SettingsNames.soundBlurb(sound),
                      selected: chosen == sound) {
                if sound.isPlus && !purchases.isPlus {
                    study.tryOut(sound)
                    model.offerPlus(.sounds, then: { choose(sound) }, declined: { study.endTrying() })
                } else {
                    choose(sound)
                }
            } lead: {
                if sound.isPlus && !purchases.isPlus { PlusTag() }
            }
        }
    }

    private func choose(_ sound: StudySound) {
        study.choose(sound)
        // A paused session and its breaks are silent. The choice is made by ear there too.
        if study.heard == nil { study.tryOut(sound) }
    }
}

extension StudyModel {
    /// False without a sound, and while a session already plays it: then there is nothing to start or to stop here.
    var canHearSample: Bool {
        trying != nil || (chosenSound != nil && heard == nil)
    }
}
