import SwiftUI
import UIKit
import DRCore

/// Settings: a menu with a search field, then one short page for each topic. The open page is kept in
/// `AppModel.settingsPage`, so coming back from the reader, the font test or Lagom Plus lands on the same page.
///
/// Each page is its own view with its own ScrollView. Nothing moves: a page replaces the one before at once.
/// Every page is drawn from the theme of the environment, which already has the Comfort filter's tint.
@MainActor
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(StudyModel.self) private var study
    @Environment(\.drTheme) private var theme

    /// The control a search result asked for.
    @State private var jump: SettingsAnchor?
    /// One voice sample player for the Listening and Voice pages, so it survives moving between the two.
    @State private var sample = SettingsSample()

    var body: some View {
        page
            .id(model.settingsPage)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.bgColor.ignoresSafeArea())
            .environment(\.drArea, model.settingsPage.area)
            .environment(\.settingsJump, $jump)
            .environment(sample)
            .onChange(of: model.settingsPage) { _, next in
                if next != .listening && next != .voice { sample.stop() }
                // A sound that is only being tried ends with the page that has its Stop button.
                study.endTrying()
                // The row that was tapped is gone; without this VoiceOver stays where it was.
                UIAccessibility.post(notification: .screenChanged, argument: nil)
            }
            .onDisappear {
                sample.stop()
                study.endTrying()
            }
    }

    @ViewBuilder
    private var page: some View {
        switch model.settingsPage {
        // Lagom Plus and Try have screens of their own; the menu leads to them.
        case .menu, .plus, .tryout: SettingsMenuPage()
        case .comfort: SettingsComfortPage()
        case .comfortFilter: SettingsComfortFilterPage()
        case .text: SettingsTextPage()
        case .fonts: SettingsFontsPage()
        case .reading: SettingsReadingPage()
        case .labs: SettingsLabsPage()
        case .listening: SettingsListeningPage()
        case .voice: SettingsVoicePage()
        case .lockScreen: SettingsLockScreenPage()
        case .study: SettingsStudyPage()
        case .sounds: SettingsSoundsPage()
        case .help: SettingsHelpPage()
        case .research: SettingsResearchPage()
        case .licenses: SettingsLicensesPage()
        }
    }
}
