import AVFoundation
import SwiftUI
import DRCore

// Names Settings shows in more than one place: the menu, the pages and the search.

enum SettingsNames {
    /// A font's own name; only "Device default" is translated.
    static func font(_ id: String) -> String {
        let face = ReaderFont.byId(id)
        return face.id == "system" ? String(localized: "Device default") : face.name
    }

    static func naturalVoice(_ voiceNumber: Int) -> String {
        String(localized: "Natural voice \(voiceNumber)")
    }

    /// The voice that would speak: a downloaded natural voice, an installed iPhone voice, or the device's own.
    @MainActor
    static func voice(_ id: String?) -> String {
        if let style = NaturalVoice.style(fromVoiceId: id), NaturalVoiceStore.shared.isInstalled {
            return naturalVoice((NaturalVoice.styles.firstIndex(of: style) ?? 0) + 1)
        }
        if let id, let voice = AVSpeechSynthesisVoice(identifier: id) { return voice.name }
        return String(localized: "Device default")
    }

    static func soundString(_ sound: StudySound) -> String {
        switch sound {
        case .white: return String(localized: "White noise")
        case .pink: return String(localized: "Pink noise")
        case .brown: return String(localized: "Brown noise")
        case .green: return String(localized: "Green noise")
        case .rain: return String(localized: "Rain")
        case .stream: return String(localized: "Stream")
        case .waves: return String(localized: "Waves")
        case .wind: return String(localized: "Wind")
        case .fan: return String(localized: "Fan")
        case .train: return String(localized: "Train")
        case .night: return String(localized: "Night")
        case .pulse: return String(localized: "Pulse")
        }
    }

    static func soundBlurb(_ sound: StudySound) -> Text {
        switch sound {
        case .white: return Text("Bright and even, like steam")
        case .pink: return Text("Softer than white, like a steady shower")
        case .brown: return Text("Low and soft, like a far-off river")
        case .green: return Text("Middle tones, like leaves in a light wind")
        case .rain: return Text("Many small drops and a few heavy ones")
        case .stream: return Text("Water running over stones")
        case .waves: return Text("Slow waves on a shore")
        case .wind: return Text("Wind that rises and falls")
        case .fan: return Text("A steady hum")
        case .train: return Text("Wheels going over the rail joints")
        case .night: return Text("A few crickets far off")
        case .pulse: return Text("A slow, soft beat")
        }
    }
}
