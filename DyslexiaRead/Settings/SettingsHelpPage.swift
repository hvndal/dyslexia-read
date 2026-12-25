import SwiftUI
import DRCore

/// Help and research: how it works, the privacy text (readable offline), support, credits and the research.
@MainActor
struct SettingsHelpPage: View {
    @Environment(AppModel.self) private var model
    @Environment(LibraryModel.self) private var library
    @Environment(\.drTheme) private var theme

    @State private var showsIntro = false

    private static let privacyURL = URL(string: "https://www.mander.tech/apps/lagom/privacy")!
    private static let supportURL = URL(string: "https://www.mander.tech/apps/lagom/support")!

    var body: some View {
        SettingsScaffold { _, _ in
            howItWorks
                .settingsAnchor(.howItWorks)

            if Bundle.main.url(forResource: "intro", withExtension: "mp4") != nil {
                AreaButton(showsIntro ? Text("Hide the intro") : Text("Watch the 25 second intro"),
                           symbol: showsIntro ? "xmark" : "play.fill", kind: .tint) {
                    showsIntro.toggle()
                }
                .settingsAnchor(.intro)
                if showsIntro { IntroVideo(theme: theme) }
            }

            privacy
                .settingsAnchor(.privacy)

            link(Text("Get help and support"), to: Self.supportURL)
                .settingsAnchor(.support)

            VStack(alignment: .leading, spacing: 0) {
                LinkRow(title: Text("Font licenses"), detail: Text("Who made the fonts, and the full texts")) {
                    model.settingsPage = .licenses
                }
                .settingsAnchor(.licenses)
                LinkRow(title: Text("What the research says"), detail: Text("What is built, why, and how sure it is")) {
                    model.settingsPage = .research
                }
                .settingsAnchor(.research)
            }

            credits
                .settingsAnchor(.credits)
        }
    }

    private var howItWorks: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(LocalizedStringKey("How it works"))
            ScreenNote(Text("Add a text: paste it, choose a file or scan a page."))
            ScreenNote(Text("Choose a page color, a font and spacing that feel calm."))
            ScreenNote(Text("A reading guide can help you keep your line."))
            ScreenNote(Text("Tap Listen to hear the words while you follow them."))
            ScreenNote(Text("Press and hold a word to hear it on its own."))
        }
    }

    private var privacy: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(LocalizedStringKey("Privacy"))
            ScreenNote(Text("Lagom collects nothing. Your texts, your settings and your place stay on your device."))
            ScreenNote(Text("There are no accounts, no ads and no tracking."))
            ScreenNote(Text("The app itself uses the internet only when you tap a button that says so: to fetch text from a link, or to download the natural voice. Buying Lagom Plus goes through Apple."))
            ScreenNote(Text("Pictures you scan or share are read on your device and are not sent anywhere."))
            ScreenNote(Text("If you back up your device, your saved texts can be part of that backup."))
            link(Text("Read the privacy policy on the web"), to: Self.privacyURL)
        }
    }

    private func link(_ title: Text, to url: URL) -> some View {
        Link(destination: url) {
            HStack(spacing: 8) {
                title
                    .font(ChromeFont.label(.body, bold: true))
                    .underline()
                    .multilineTextAlignment(.leading)
                Image(systemName: "arrow.up.right")
                    .accessibilityHidden(true)
            }
            .foregroundStyle(theme.textColor)
            .frame(maxWidth: .infinity, minHeight: AppMetrics.minTarget, alignment: .leading)
            .contentShape(Rectangle())
        }
    }

    private var credits: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(LocalizedStringKey("Credits"))
            SettingsGroupTitle(title: Text("Voices"))
            ScreenNote(Text("The device voices are made by Apple and come with your device."))
            ScreenNote(Text("The natural voice is Supertonic 3 by Supertone, used under its own license."))
            link(Text("Read the voice license"), to: NaturalVoice.licenseURL)
            if !library.books.isEmpty {
                SettingsGroupTitle(title: Text("Books"))
                ForEach(library.books) { book in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: book.title)
                            .font(ChromeFont.label(.body, bold: true))
                            .foregroundStyle(theme.textColor)
                        SmallPrint(Text(verbatim: book.credit))
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
