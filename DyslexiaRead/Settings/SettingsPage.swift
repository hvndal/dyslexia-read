import SwiftUI
import DRCore

/// The pages of Settings. One short page per topic, so everything can be found by looking and tapping.
enum SettingsPage: String, CaseIterable, Identifiable {
    case menu
    case plus, comfort, text, reading, listening, study, tryout, help
    // Pages inside a topic
    case comfortFilter, fonts, labs, voice, lockScreen, sounds, research, licenses

    var id: String { rawValue }

    /// The topics on the menu, in order. Lagom Plus comes first until it is bought, then last.
    static func topics(isPlus: Bool) -> [SettingsPage] {
        let topics: [SettingsPage] = [.comfort, .text, .reading, .listening, .study, .tryout, .help]
        return isPlus ? topics + [.plus] : [.plus] + topics
    }

    /// Where Back leads inside Settings.
    var parent: SettingsPage {
        switch self {
        case .menu, .plus, .comfort, .text, .reading, .listening, .study, .tryout, .help: return .menu
        case .comfortFilter: return .comfort
        case .fonts: return .text
        case .labs: return .reading
        case .voice, .lockScreen: return .listening
        case .sounds: return .study
        case .research, .licenses: return .help
        }
    }

    /// The colour of the page.
    var area: AppArea {
        switch self {
        case .menu, .comfort, .comfortFilter: return .comfort
        case .text, .fonts: return .read
        case .reading, .labs, .plus: return .library
        case .listening, .voice, .lockScreen: return .listen
        case .study, .sounds: return .study
        case .tryout: return .tryout
        case .help, .research, .licenses: return .read
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .menu: return LocalizedStringKey("Settings")
        case .plus: return LocalizedStringKey("Lagom Plus")
        case .comfort: return LocalizedStringKey("Comfort")
        case .comfortFilter: return LocalizedStringKey("Comfort filter")
        case .text: return LocalizedStringKey("Text")
        case .fonts: return LocalizedStringKey("Fonts")
        case .reading: return LocalizedStringKey("Reading view")
        case .labs: return LocalizedStringKey("Labs")
        case .listening: return LocalizedStringKey("Listening")
        case .voice: return LocalizedStringKey("Voice")
        case .lockScreen: return LocalizedStringKey("Lock Screen")
        case .study: return LocalizedStringKey("Study and sound")
        case .sounds: return LocalizedStringKey("Background sound")
        case .tryout: return LocalizedStringKey("Try")
        case .help: return LocalizedStringKey("Help and research")
        case .research: return LocalizedStringKey("What the research says")
        case .licenses: return LocalizedStringKey("Font licenses")
        }
    }

    /// Always shown beside the title.
    var symbol: String {
        switch self {
        case .menu: return "gearshape"
        case .plus: return "star"
        case .comfort, .comfortFilter: return "leaf"
        case .text, .fonts: return "textformat.size"
        case .reading: return "book"
        case .labs: return "flask"
        case .listening, .voice: return "headphones"
        case .lockScreen: return "lock"
        case .study: return "timer"
        case .sounds: return "waveform"
        case .tryout: return "eyeglasses"
        case .help, .research, .licenses: return "info.circle"
        }
    }
}
