import SwiftUI
import UserNotifications
import DRCore

/// Study and sound: the sound, what a session does, and the two reminders.
@MainActor
struct SettingsStudyPage: View {
    @Environment(AppModel.self) private var model
    @Environment(StudyModel.self) private var study
    @Environment(\.scenePhase) private var scenePhase

    /// iOS does not allow notifications: it said no when the switch was tapped, or it was changed there later.
    @State private var notifyRefused = false

    var body: some View {
        let settings = study.settings
        SettingsScaffold { _, _ in
            soundCard(settings)
                .settingsAnchor(.soundNow)

            LinkRow(title: Text("Choose a sound"), detail: Text("White, pink, brown, rain, stream, waves, fan")) {
                model.settingsPage = .sounds
            }
            .settingsAnchor(.chooseSound)

            session(settings)

            VStack(alignment: .leading, spacing: 8) {
                SettingsGroupTitle(title: Text("Tired-eyes reminder"),
                                   detail: Text("A calm suggestion to listen instead. Never interrupts."))
                SettingsMinutePills(options: SettingsListeningOptions.tiredNudge,
                                    current: model.settings.tiredNudgeMinutes) { minutes in
                    model.settings.tiredNudgeMinutes = minutes
                }
            }
            .settingsAnchor(.tiredReminder)

            OnOffRow(title: Text("Rest reminder"),
                     detail: Text("After 20 minutes of reading, a quiet line suggests looking up and away for 20 seconds. After 45 minutes it suggests a longer break. Never in the middle of a sentence."),
                     isOn: model.settings.restReminder) {
                model.settings.restReminder.toggle()
            }
            .settingsAnchor(.restReminder)
            SmallPrint(Text("While a study session runs, its breaks take the place of both reminders."))
        }
        // Again after a visit to iOS Settings.
        .task(id: scenePhase) { await checkNotify() }
    }

    private func soundCard(_ settings: StudySettings) -> some View {
        let sound = study.chosenSound
        let quieter = SettingsVolume.next(after: settings.volume, louder: false)
        let louder = SettingsVolume.next(after: settings.volume, louder: true)
        return VStack(alignment: .leading, spacing: 6) {
            AreaCard {
                RowStack {
                    IconTile(symbol: StudyWords.soundSymbol(sound))
                    RowWords(title: sound.map { Text(verbatim: SettingsNames.soundString($0)) } ?? Text("No sound"),
                             detail: sound.map(SettingsNames.soundBlurb) ?? Text("Silence while you study"),
                             onTint: true)
                }
                .accessibilityElement(children: .combine)
                if study.canHearSample {
                    let trying = study.trying != nil
                    AreaButton(trying ? Text("Stop") : Text("Hear it"), symbol: trying ? "stop.fill" : "play.fill") {
                        if trying { study.endTrying() } else { study.tryOut(sound) }
                    }
                }
            }
            StepRow(title: Text("Volume"), value: Text(StudyWords.volume(settings.volume)),
                    canLess: quieter != nil, canMore: louder != nil,
                    onLess: { if let quieter { study.setVolume(quieter) } },
                    onMore: { if let louder { study.setVolume(louder) } })
            SmallPrint(Text("Some people like a steady sound. Others read better in silence."))
        }
    }

    private func session(_ settings: StudySettings) -> some View {
        let range = StudyPlan.ownRestRange
        let breakMinutes: Int = settings.own.restMinutes
        return VStack(alignment: .leading, spacing: 0) {
            OnOffRow(title: Text("Quieter while listening"), detail: Text("The sound gets softer while a voice reads aloud"),
                     isOn: settings.quieterWhileListening) {
                study.settings.quieterWhileListening.toggle()
            }
            .settingsAnchor(.quieter)
            OnOffRow(title: Text("Finish the sentence first"),
                     detail: Text("The break waits for you, up to a minute"), isOn: settings.finishSentence) {
                study.settings.finishSentence.toggle()
            }
            .settingsAnchor(.finishSentence)
            OnOffRow(title: Text("Soft chime at the end"), detail: Text("One quiet tone, no alarm"),
                     isOn: settings.chime) {
                study.settings.chime.toggle()
            }
            .settingsAnchor(.chime)
            OnOffRow(title: Text("Tell me when the time is up"),
                     detail: Text("A notification while the app is not open"), isOn: settings.notify) {
                setNotify(!study.settings.notify)
            }
            .settingsAnchor(.notify)
            if notifyRefused {
                SmallPrint(Text("Notifications are not allowed. You can change that in iOS Settings."))
                    .padding(.vertical, 8)
            }
            StepRow(title: Text("Break"), value: Text("\(breakMinutes) minutes"),
                    canLess: breakMinutes > range.lowerBound, canMore: breakMinutes < range.upperBound,
                    onLess: { study.settings.own.restMinutes = breakMinutes - 1 },
                    onMore: { study.settings.own.restMinutes = breakMinutes + 1 })
                .settingsAnchor(.breakLength)
            SmallPrint(Text("The length of the break in My own session."))
                .padding(.vertical, 6)
            OnOffRow(title: Text("Keep the screen awake"), detail: Text("Only while a session is running"),
                     isOn: settings.keepAwake) {
                study.settings.keepAwake.toggle()
            }
            .settingsAnchor(.keepAwake)
        }
    }

    /// iOS is asked only now, when the person switches it on.
    private func setNotify(_ on: Bool) {
        notifyRefused = false
        guard on else {
            study.settings.notify = false
            return
        }
        Task { @MainActor in
            let allowed = await StudyNotice.allow()
            study.settings.notify = allowed
            notifyRefused = !allowed
        }
    }

    /// The switch can still say On after notifications were turned off in iOS Settings. Then the page says so.
    private func checkNotify() async {
        guard scenePhase == .active else { return }
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        if status != .denied {
            notifyRefused = false
        } else if study.settings.notify {
            notifyRefused = true
        }
    }
}
